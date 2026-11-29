use std::collections::BTreeMap;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use anyhow::{Context, Result, bail};
use base64::Engine as _;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

use crate::engine::{Row, State};

pub const MISSING_BASE: usize = 1 << 41;
pub const MESSAGE: &str = "Downloaded files are missing or unavailable. Automatic downloading is blocked.";

#[derive(Clone, Serialize, Deserialize)]
pub struct MissingTorrent {
    pub row: Row,
    pub record: Value,
    pub metainfo: String,
}

#[derive(Serialize, Deserialize)]
pub struct MissingStore {
    version: u32,
    next_id: usize,
    pub entries: BTreeMap<String, MissingTorrent>,
    #[serde(skip)]
    path: PathBuf,
}

pub fn atomic_json(path: &Path, value: &impl Serialize) -> Result<()> {
    use std::os::unix::fs::OpenOptionsExt;
    static SEQUENCE: AtomicU64 = AtomicU64::new(0);
    let parent = path.parent().context("state path has no parent")?;
    std::fs::create_dir_all(parent)?;
    let temporary = parent.join(format!(".magnet-{}-{}.tmp", std::process::id(), SEQUENCE.fetch_add(1, Ordering::Relaxed)));
    let result = (|| {
        let mut file = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&temporary)?;
        serde_json::to_writer(&mut file, value)?;
        file.write_all(b"\n")?;
        file.sync_all()?;
        std::fs::rename(&temporary, path)?;
        std::fs::File::open(parent)?.sync_all()?;
        Ok(())
    })();
    if result.is_err() { let _ = std::fs::remove_file(temporary); }
    result
}

pub fn inventory(bytes: &[u8], folder: &Path, only_files: Option<&[usize]>) -> Result<(String, Vec<(PathBuf, u64)>)> {
    let torrent = librqbit::torrent_from_bytes(bytes).context("invalid saved torrent metadata")?;
    let info = torrent.info.data.validate().context("unsafe saved torrent metadata")?;
    let name = info.name().map(|name| name.into_owned()).unwrap_or_else(|| torrent.info_hash.as_string());
    let mut files = Vec::new();
    for (index, detail) in info.iter_file_details().enumerate() {
        if detail.attrs().padding || only_files.is_some_and(|selected| !selected.contains(&index)) { continue; }
        files.push((folder.join(detail.filename.to_pathbuf()), detail.len));
    }
    Ok((name, files))
}

pub fn files_unavailable(files: &[(PathBuf, u64)]) -> bool {
    files.iter().any(|(path, length)| std::fs::metadata(path).map_or(true, |metadata| !metadata.is_file() || metadata.len() < *length))
}

impl MissingStore {
    pub fn load(data: &Path) -> Result<Self> {
        let path = data.join("missing-files.json");
        let mut store = match std::fs::read(&path) {
            Ok(bytes) => serde_json::from_slice::<Self>(&bytes).context("could not read missing-files state; existing data was preserved")?,
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => Self { version: 1, next_id: MISSING_BASE, entries: BTreeMap::new(), path: path.clone() },
            Err(error) => return Err(error.into()),
        };
        if store.version != 1 || store.next_id < MISSING_BASE { bail!("unsupported missing-files state"); }
        for (hash, entry) in &store.entries {
            anyhow::ensure!(hash.len() == 40 && hash.bytes().all(|byte| byte.is_ascii_hexdigit()) && hash == &entry.row.info_hash && entry.row.state == State::MissingFiles && entry.row.id >= MISSING_BASE && entry.row.id < store.next_id, "invalid missing-file entry");
        }
        store.path = path;
        Ok(store)
    }

    pub fn save(&self) -> Result<()> { atomic_json(&self.path, self) }

    pub fn find(&self, id: usize) -> Option<MissingTorrent> {
        self.entries.values().find(|entry| entry.row.id == id).cloned()
    }

    pub fn insert(&mut self, mut row: Row, record: Value, bytes: &[u8]) -> Result<()> {
        if self.entries.contains_key(&row.info_hash) { return Ok(()); }
        row.id = self.next_id;
        self.next_id = self.next_id.checked_add(1).context("too many missing-file entries")?;
        row.state = State::MissingFiles;
        row.down = 0.0; row.up = 0.0; row.eta = None; row.peers = 0;
        row.error = Some(MESSAGE.into());
        self.entries.insert(row.info_hash.clone(), MissingTorrent { row, record, metainfo: base64::prelude::BASE64_STANDARD.encode(bytes) });
        self.save()
    }

    pub fn forget(&mut self, hash: &str) -> Result<()> {
        let previous = self.entries.remove(hash);
        if let Err(error) = self.save() {
            if let Some(previous) = previous { self.entries.insert(hash.into(), previous); }
            return Err(error);
        }
        Ok(())
    }

    // Aparta las entradas antes de que librqbit abra archivos o restaure las descargas.
    pub fn preflight(&mut self, session: &Path) -> Result<()> {
        let path = session.join("session.json");
        let mut value: Value = match std::fs::read(&path) {
            Ok(bytes) => serde_json::from_slice(&bytes).context("invalid saved torrent session")?,
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => return Ok(()),
            Err(error) => return Err(error.into()),
        };
        let torrents = value.get_mut("torrents").and_then(Value::as_object_mut).context("invalid saved torrent list")?;
        let mut removed = Vec::new();
        for (id, record) in torrents.iter() {
            let hash = record.get("info_hash").and_then(Value::as_str).context("saved torrent has no info hash")?;
            anyhow::ensure!(hash.len() == 40 && hash.bytes().all(|byte| byte.is_ascii_hexdigit()), "invalid saved torrent hash");
            if self.entries.contains_key(hash) { removed.push(id.clone()); continue; }
            let folder = PathBuf::from(record.get("output_folder").and_then(Value::as_str).context("saved torrent has no output folder")?);
            let only_files: Option<Vec<usize>> = serde_json::from_value(record.get("only_files").cloned().unwrap_or(Value::Null))?;
            let bytes = std::fs::read(session.join(format!("{hash}.torrent"))).unwrap_or_default();
            let inventory = inventory(&bytes, &folder, only_files.as_deref());
            if inventory.as_ref().is_ok_and(|(_, files)| !files_unavailable(files)) { continue; }
            let (name, files) = inventory.unwrap_or_else(|_| (hash.to_owned(), Vec::new()));
            let row = Row { id: 0, info_hash: hash.into(), name, state: State::MissingFiles, done: 0,
                total: files.iter().map(|(_, length)| length).sum(), down: 0.0, up: 0.0, eta: None,
                peers: 0, uploaded: 0, folder, error: Some(MESSAGE.into()) };
            self.insert(row, record.clone(), &bytes)?;
            removed.push(id.clone());
        }
        if !removed.is_empty() {
            for id in removed { torrents.remove(&id); }
            atomic_json(&path, &value)?;
        }
        Ok(())
    }
}

pub fn runtime_record(hash: &str, folder: &Path, only_files: Option<Vec<usize>>, trackers: Vec<String>) -> Value {
    json!({"info_hash":hash,"output_folder":folder,"only_files":only_files,"trackers":trackers,"is_paused":true})
}

#[cfg(test)]
mod tests {
    use super::*;
    static COUNTER: AtomicU64 = AtomicU64::new(0);
    struct Fixture { root: PathBuf, bytes: Vec<u8>, hash: String }
    impl Fixture {
        fn new(present: bool, paused: bool) -> Self {
            let root = std::env::temp_dir().join(format!("magnet-missing-test-{}-{}", std::process::id(), COUNTER.fetch_add(1, Ordering::Relaxed)));
            std::fs::create_dir_all(root.join("session")).unwrap();
            std::fs::create_dir_all(root.join("downloads")).unwrap();
            let mut bytes = b"d4:infod6:lengthi4e4:name8:file.txt12:piece lengthi4e6:pieces20:".to_vec();
            bytes.extend([0u8; 20]); bytes.extend(b"ee");
            let hash = librqbit::torrent_from_bytes(&bytes).unwrap().info_hash.as_string();
            std::fs::write(root.join("session").join(format!("{hash}.torrent")), &bytes).unwrap();
            let record = runtime_record(&hash, &root.join("downloads"), None, vec![]);
            let mut record = record;
            record["is_paused"] = json!(paused);
            atomic_json(&root.join("session/session.json"), &json!({"torrents":{"0":record}})).unwrap();
            if present { std::fs::write(root.join("downloads/file.txt"), [0u8;4]).unwrap(); }
            Self { root, bytes, hash }
        }
        fn count(&self) -> usize {
            let saved: Value = serde_json::from_slice(&std::fs::read(self.root.join("session/session.json")).unwrap()).unwrap();
            saved["torrents"].as_object().unwrap().len()
        }
    }
    impl Drop for Fixture { fn drop(&mut self) { let _ = std::fs::remove_dir_all(&self.root); } }

    #[test]
    fn deleted_files_are_quarantined_before_restore_and_stay_blocked() {
        let f = Fixture::new(false, false);
        let mut store = MissingStore::load(&f.root).unwrap();
        store.preflight(&f.root.join("session")).unwrap();
        assert_eq!(f.count(),0);
        let entry = store.entries.get(&f.hash).unwrap();
        assert_eq!(entry.row.state, State::MissingFiles);
        assert_eq!(base64::prelude::BASE64_STANDARD.decode(&entry.metainfo).unwrap(), f.bytes);
        assert!(!f.root.join("downloads/file.txt").exists());
        let mut restored = MissingStore::load(&f.root).unwrap();
        restored.preflight(&f.root.join("session")).unwrap();
        assert_eq!(restored.entries.len(),1);
        assert!(!f.root.join("downloads/file.txt").exists());
        // Restaurar el archivo no debe autorizar una descarga por sí solo.
        std::fs::write(f.root.join("downloads/file.txt"),b"keep").unwrap();
        let record = runtime_record(&f.hash,&f.root.join("downloads"),None,vec![]);
        atomic_json(&f.root.join("session/session.json"),&json!({"torrents":{"0":record}})).unwrap();
        restored.preflight(&f.root.join("session")).unwrap();
        assert_eq!(f.count(),0);
        restored.forget(&f.hash).unwrap();
        assert_eq!(std::fs::read(f.root.join("downloads/file.txt")).unwrap(),b"keep");
    }

    #[test]
    fn present_partial_and_paused_downloads_keep_their_resume_state() {
        for paused in [false,true] {
            let f = Fixture::new(true,paused);
            let path = f.root.join("session/session.json");
            let previous = std::fs::read(&path).unwrap();
            let mut store = MissingStore::load(&f.root).unwrap();
            store.preflight(&f.root.join("session")).unwrap();
            assert!(store.entries.is_empty());
            assert_eq!(std::fs::read(path).unwrap(),previous);
        }
    }

    #[test]
    fn truncated_files_are_blocked_but_unselected_files_are_ignored() {
        let f = Fixture::new(true,false);
        std::fs::write(f.root.join("downloads/file.txt"),b"x").unwrap();
        let mut store = MissingStore::load(&f.root).unwrap();
        store.preflight(&f.root.join("session")).unwrap();
        assert_eq!(store.entries.len(),1);
        assert!(inventory(&f.bytes,&f.root.join("downloads"),Some(&[])).unwrap().1.is_empty());
    }

    #[test]
    fn multifile_inventory_excludes_padding_and_unselected_paths() {
        fn encode(value: &Value) -> Vec<u8> {
            match value {
                Value::String(text) => [format!("{}:",text.len()).into_bytes(),text.as_bytes().to_vec()].concat(),
                Value::Number(number) => format!("i{number}e").into_bytes(),
                Value::Array(items) => [b"l".to_vec(),items.iter().flat_map(encode).collect(),b"e".to_vec()].concat(),
                Value::Object(fields) => [b"d".to_vec(),fields.iter().flat_map(|(key,value)| [encode(&json!(key)),encode(value)].concat()).collect(),b"e".to_vec()].concat(),
                _ => panic!("unsupported fixture value"),
            }
        }
        let bytes = encode(&json!({"info":{"name":"bundle","piece length":4,"pieces":"\0".repeat(60),"files":[
            {"length":4,"path":["padding"],"attr":"p"},
            {"length":4,"path":["kept.txt"]},
            {"length":4,"path":["ignored.txt"]}
        ]}}));
        let folder = Path::new("/tmp/downloads/bundle");
        let (_,files) = inventory(&bytes,folder,Some(&[1])).unwrap();
        assert_eq!(files,vec![(folder.join("kept.txt"),4)]);
        assert_eq!(inventory(&bytes,folder,None).unwrap().1.len(),2);
    }

    #[test]
    fn corrupt_state_is_preserved_and_blocks_startup() {
        let f = Fixture::new(false,false);
        let path = f.root.join("missing-files.json");
        std::fs::write(&path,b"broken").unwrap();
        assert!(MissingStore::load(&f.root).is_err());
        assert_eq!(std::fs::read(path).unwrap(),b"broken");
        assert_eq!(f.count(),1);
    }
}
