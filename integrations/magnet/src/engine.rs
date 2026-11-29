//! The BitTorrent side: a librqbit session that downloads to the user's
//! downloads folder, remembers what it was doing across restarts, and keeps
//! seeding finished torrents while Magnet is open.

use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use base64::Engine as _;
use crate::missing::{self, MissingStore};

use anyhow::{Context, Result};
use librqbit::{
    AddTorrent, AddTorrentOptions, ListenerMode, ListenerOptions, Session, SessionOptions,
    SessionPersistenceConfig, TorrentStatsState, api::TorrentIdOrHash,
};

pub fn download_dir() -> PathBuf {
    if let Some(d) = std::env::var_os("MAGNET_DOWNLOAD_DIR") {
        return PathBuf::from(d);
    }
    dirs::download_dir()
        .or_else(|| dirs::home_dir().map(|h| h.join("Downloads")))
        .unwrap_or_else(|| PathBuf::from("Downloads"))
}

/// One-time carry-over from the app's old name: copy `torrentrum`'s resume
/// state into `magnet`'s data folder so unfinished downloads still resume.
/// Copy, not move, so an old instance that's still running is undisturbed.
pub fn migrate_old_data() {
    if std::env::var_os("MAGNET_DATA_DIR").is_some() {
        return;
    }
    let Some(base) = dirs::data_dir() else { return };
    let (old, new) = (base.join("torrentrum/session"), base.join("magnet/session"));
    if new.exists() || !old.is_dir() {
        return;
    }
    if std::fs::create_dir_all(&new).is_err() {
        return;
    }
    for entry in std::fs::read_dir(&old).into_iter().flatten().flatten() {
        let _ = std::fs::copy(entry.path(), new.join(entry.file_name()));
    }
}

pub fn data_dir() -> PathBuf {
    if let Some(d) = std::env::var_os("MAGNET_DATA_DIR") {
        return PathBuf::from(d);
    }
    dirs::data_dir()
        .unwrap_or_else(std::env::temp_dir)
        .join("magnet")
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
pub enum State {
    Starting,
    Downloading,
    Seeding,
    Paused,
    Done,
    Error,
    MissingFiles,
}

#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
pub struct Row {
    pub id: usize,
    pub info_hash: String,
    pub name: String,
    pub state: State,
    pub done: u64,
    pub total: u64,
    pub down: f64,
    pub up: f64,
    pub eta: Option<u64>,
    pub peers: usize,
    pub uploaded: u64,
    pub folder: PathBuf,
    pub error: Option<String>,
}

impl Row {
    pub fn fraction(&self) -> f64 {
        if self.total == 0 { 0.0 } else { self.done as f64 / self.total as f64 }
    }
}

pub struct Engine {
    session: Arc<Session>,
    pub out: PathBuf,
    missing: Mutex<MissingStore>,
    state_dir: PathBuf,
    operations: tokio::sync::Mutex<()>,
}

impl Engine {
    pub async fn start() -> Result<Self> {
        let out = download_dir();
        std::fs::create_dir_all(&out).with_context(|| format!("creating {}", out.display()))?;
        let mut missing = MissingStore::load(&data_dir())?;
        let state = data_dir().join("session");
        missing.preflight(&state)?;
        std::fs::create_dir_all(&state).ok();
        let trackers = crate::magnet::TRACKERS
            .iter()
            .filter_map(|t| t.parse().ok())
            .collect();
        let opts = SessionOptions {
            fastresume: true,
            persistence: Some(SessionPersistenceConfig::Json { folder: Some(state.clone()) }),
            listen: Some(ListenerOptions {
                mode: ListenerMode::TcpAndUtp,
                listen_addr: (std::net::Ipv6Addr::UNSPECIFIED, 0).into(),
                enable_upnp_port_forwarding: true,
                ..Default::default()
            }),
            trackers,
            client_name_and_version: Some(format!("magnet {}", env!("CARGO_PKG_VERSION"))),
            ..Default::default()
        };
        let session = Session::new_with_opts(out.clone(), opts)
            .await
            .context("starting the torrent engine")?;
        Ok(Self { session, out, missing: Mutex::new(missing), state_dir: state, operations: tokio::sync::Mutex::new(()) })
    }

    /// Queue a magnet. Returns the torrent's id.
    pub async fn add(&self, magnet: &str) -> Result<usize> {
        let resp = self
            .session
            .add_torrent(
                AddTorrent::from_url(magnet),
                Some(AddTorrentOptions {
                    // lets an interrupted download resume / a finished one seed
                    overwrite: true,
                    ..Default::default()
                }),
            )
            .await?;
        let handle = resp.into_handle().context("torrent was not added")?;
        Ok(handle.id())
    }

    /// Queue a local .torrent file.
    pub async fn add_file(&self, path: &str) -> Result<usize> {
        let _operation = self.operations.lock().await;
        let bytes = tokio::fs::read(path).await.with_context(|| format!("reading {path}"))?;
        let hash = librqbit::torrent_from_bytes(&bytes)?.info_hash.as_string();
        if let Some(entry) = self.missing.lock().unwrap().entries.get(&hash) { return Ok(entry.row.id); }
        let resp = self
            .session
            .add_torrent(
                AddTorrent::from_bytes(bytes),
                Some(AddTorrentOptions { overwrite: true, ..Default::default() }),
            )
            .await?;
        Ok(resp.into_handle().context("torrent was not added")?.id())
    }

    pub fn rows(&self) -> Vec<Row> {
        let mut rows = self.session.with_torrents(|it| {
            it.map(|(id, h)| {
                let st = h.stats();
                let live = st.live.as_ref();
                let state = match st.state {
                    TorrentStatsState::Initializing { .. } => State::Starting,
                    TorrentStatsState::Paused if st.finished => State::Done,
                    TorrentStatsState::Paused => State::Paused,
                    TorrentStatsState::Error => State::Error,
                    TorrentStatsState::Live if st.finished => State::Seeding,
                    TorrentStatsState::Live => State::Downloading,
                };
                let mbps = |m: f64| m * 1024.0 * 1024.0;
                Row {
                    id,
                    info_hash: h.info_hash().as_string(),
                    name: h.name().unwrap_or_else(|| h.info_hash().as_string()),
                    state,
                    done: st.progress_bytes,
                    total: st.total_bytes,
                    down: live.map(|l| mbps(l.download_speed.mbps)).unwrap_or(0.0),
                    up: live.map(|l| mbps(l.upload_speed.mbps)).unwrap_or(0.0),
                    eta: if st.finished {
                        None
                    } else {
                        live.and_then(|l| {
                            let sp = mbps(l.download_speed.mbps);
                            (sp > 1.0).then(|| (st.total_bytes.saturating_sub(st.progress_bytes) as f64 / sp) as u64)
                        })
                    },
                    peers: live.map(|l| l.snapshot.peer_stats.live as usize).unwrap_or(0),
                    uploaded: st.uploaded_bytes,
                    folder: h.output_folder().to_path_buf(),
                    error: st.error.clone(),
                }
            })
            .collect::<Vec<_>>()
        });
        let missing = self.missing.lock().unwrap();
        rows.retain(|row| !missing.entries.contains_key(&row.info_hash));
        rows.extend(missing.entries.values().map(|entry| entry.row.clone()));
        rows.sort_by_key(|r| r.id);
        rows
    }

    pub fn is_missing(&self, id: usize) -> bool { self.missing.lock().unwrap().find(id).is_some() }

    pub async fn check_files(&self) -> Result<()> {
        let _operation = self.operations.lock().await;
        self.check_files_locked().await
    }

    async fn check_files_locked(&self) -> Result<()> {
        let handles = self.session.with_torrents(|items| items.map(|(_, handle)| handle.clone()).collect::<Vec<_>>());
        let missing = tokio::task::spawn_blocking(move || handles.into_iter().filter(|handle| {
            if matches!(handle.stats().state, TorrentStatsState::Initializing { .. }) { return false; }
            handle.with_metadata(|metadata| {
                let selected = handle.only_files();
                let files = metadata.file_infos.iter().enumerate()
                    .filter(|(index,file)| !file.attrs.padding && selected.as_ref().is_none_or(|selected| selected.contains(index)))
                    .map(|(_,file)| (handle.output_folder().join(&file.relative_filename),file.len)).collect::<Vec<_>>();
                missing::files_unavailable(&files)
            }).unwrap_or(false)
        }).collect::<Vec<_>>()).await?;
        for handle in missing {
            let hash = handle.info_hash().as_string();
            if !handle.is_paused() { let _ = self.session.pause(&handle).await; }
            let row = self.rows().into_iter().find(|row| row.info_hash == hash).context("download disappeared during file check")?;
            let bytes = handle.with_metadata(|metadata| metadata.torrent_bytes.to_vec()).unwrap_or_default();
            let record = missing::runtime_record(&hash, handle.output_folder(), handle.only_files(), handle.shared().trackers.iter().map(ToString::to_string).collect());
            self.missing.lock().unwrap().insert(row, record, &bytes)?;
            self.session.delete(TorrentIdOrHash::Id(handle.id()), false).await?;
        }
        Ok(())
    }

    pub async fn redownload(&self, id: usize) -> Result<()> {
        let _operation = self.operations.lock().await;
        let entry = self.missing.lock().unwrap().find(id).context("this download has no missing-file warning")?;
        let bytes = base64::prelude::BASE64_STANDARD.decode(&entry.metainfo)?;
        if bytes.is_empty() { anyhow::bail!("Saved torrent metadata is unavailable. Remove this entry, then add the original magnet link or torrent file again."); }
        let selected: Option<Vec<usize>> = serde_json::from_value(entry.record.get("only_files").cloned().unwrap_or(serde_json::Value::Null))?;
        self.remove_managed(&entry.row.info_hash).await?;
        self.clear_resume(&entry.row.info_hash)?;
        let response = self.session.add_torrent(AddTorrent::from_bytes(bytes), Some(AddTorrentOptions {
            overwrite:true, output_folder:Some(entry.row.folder.to_string_lossy().into_owned()), only_files:selected,
            ..Default::default()
        })).await?;
        let handle = response.into_handle().context("torrent was not added")?;
        let result = self.missing.lock().unwrap().forget(&entry.row.info_hash);
        if let Err(error) = result {
            let _ = self.session.pause(&handle).await;
            return Err(error);
        }
        Ok(())
    }

    /// Pause a running torrent, or resume a paused one.
    pub async fn toggle(&self, id: usize) -> Result<()> {
        let _operation = self.operations.lock().await;
        self.check_files_locked().await?;
        if self.is_missing(id) { anyhow::bail!("Files are missing. Choose Download again explicitly."); }
        let h = self
            .session
            .get(TorrentIdOrHash::Id(id))
            .context("no such torrent")?;
        if h.is_paused() {
            self.session.unpause(&h).await
        } else {
            self.session.pause(&h).await
        }
    }

    /// Forget a torrent. Files on disk are kept unless `delete_files`.
    pub async fn remove(&self, id: usize, delete_files: bool) -> Result<()> {
        let _operation = self.operations.lock().await;
        let entry = self.missing.lock().unwrap().find(id);
        if let Some(entry) = entry {
            if delete_files { anyhow::bail!("Files are missing. Use Remove to forget the entry and keep any remaining files."); }
            self.remove_managed(&entry.row.info_hash).await?;
            self.clear_resume(&entry.row.info_hash)?;
            return self.missing.lock().unwrap().forget(&entry.row.info_hash);
        }
        self.session.delete(TorrentIdOrHash::Id(id), delete_files).await
    }

    async fn remove_managed(&self, hash: &str) -> Result<()> {
        let id = self.session.with_torrents(|items| items.filter_map(|(id, handle)| (handle.info_hash().as_string() == hash).then_some(id)).next());
        if let Some(id) = id { self.session.delete(TorrentIdOrHash::Id(id), false).await?; }
        Ok(())
    }

    fn clear_resume(&self, hash: &str) -> Result<()> {
        anyhow::ensure!(hash.len() == 40 && hash.bytes().all(|byte| byte.is_ascii_hexdigit()), "invalid torrent hash");
        for extension in ["bitv", "torrent"] {
            match std::fs::remove_file(self.state_dir.join(format!("{hash}.{extension}"))) {
                Ok(()) => {},
                Err(error) if error.kind() == std::io::ErrorKind::NotFound => {},
                Err(error) => return Err(error.into()),
            }
        }
        Ok(())
    }

    pub fn stop(&self) {
        // Persistence is flushed as torrents change state; cancelling the session
        // closes sockets cleanly.
        let s = self.session.clone();
        tokio::spawn(async move { s.stop().await });
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    async fn engine(root: &std::path::Path) -> Engine {
        let out = root.join("downloads");
        let state_dir = root.join("session");
        let mut missing = MissingStore::load(root).unwrap();
        missing.preflight(&state_dir).unwrap();
        let session = Session::new_with_opts(out.clone(), SessionOptions {
            dht: None, disable_trackers: true, fastresume: true,
            persistence: Some(SessionPersistenceConfig::Json { folder: Some(state_dir.clone()) }),
            ..Default::default()
        }).await.unwrap();
        Engine { session, out, missing: Mutex::new(missing), state_dir, operations: tokio::sync::Mutex::new(()) }
    }

    #[tokio::test]
    async fn deleted_payload_stays_missing_until_explicit_retry() {
        let root = std::env::temp_dir().join(format!("magnet-engine-test-{}",std::process::id()));
        std::fs::create_dir_all(root.join("downloads")).unwrap();
        let torrent = root.join("example.torrent");
        let mut bytes = b"d4:infod6:lengthi4e4:name8:file.txt12:piece lengthi4e6:pieces20:".to_vec();
        bytes.extend([0xa9,0x4a,0x8f,0xe5,0xcc,0xb1,0x9b,0xa6,0x1c,0x4c,0x08,0x73,0xd3,0x91,0xe9,0x87,0x98,0x2f,0xbb,0xd3]); bytes.extend(b"ee");
        std::fs::write(root.join("downloads/file.txt"),b"test").unwrap();
        std::fs::write(&torrent,bytes).unwrap();
        let first = engine(&root).await;
        let id = first.add_file(torrent.to_str().unwrap()).await.unwrap();
        let handle = first.session.get(TorrentIdOrHash::Id(id)).unwrap();
        handle.wait_until_initialized().await.unwrap();
        first.check_files().await.unwrap();
        assert!(handle.stats().finished);
        assert!(!first.is_missing(id));
        let file = root.join("downloads/file.txt");
        std::fs::remove_file(&file).unwrap();
        first.check_files().await.unwrap();
        let missing = first.rows().pop().unwrap();
        assert_eq!(missing.state,State::MissingFiles);
        assert!(!file.exists());
        assert!(first.toggle(missing.id).await.is_err());
        assert_eq!(first.add_file(torrent.to_str().unwrap()).await.unwrap(),missing.id);
        assert!(!file.exists());
        first.session.stop().await;
        drop(first);
        let second = engine(&root).await;
        assert_eq!(second.rows()[0].state,State::MissingFiles);
        assert!(!file.exists());
        let stale = second.state_dir.join(format!("{}.bitv",missing.info_hash));
        std::fs::write(stale,[255u8;64]).unwrap();
        second.redownload(missing.id).await.unwrap();
        let row = second.rows().pop().unwrap();
        let handle = second.session.get(TorrentIdOrHash::Id(row.id)).unwrap();
        handle.wait_until_initialized().await.unwrap();
        assert!(file.exists());
        assert!(!handle.stats().finished);
        assert_eq!(handle.stats().progress_bytes,0);
        second.check_files().await.unwrap();
        assert!(second.missing.lock().unwrap().entries.is_empty());
        second.remove(row.id,false).await.unwrap();
        assert!(file.exists());
        second.session.stop().await;
        std::fs::remove_dir_all(root).unwrap();
    }
}
