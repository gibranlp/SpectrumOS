# Hosting security review — 2026-11-17

Read-only inspection; no hosting files were changed or removed.

## Findings

Ten unexplained PHP marker files remain under public_html. Each contains only a PHP echo statement printing the same 32-character marker. They are not command-execution web shells. Their origin is unknown; an authorized test is possible. One additional marker exists in .trash.

- `public_html/images/_pf579caed.php`
- `public_html/images/_p4b4eb2e0.php`
- `public_html/downloads/_p4931e5ce.php`
- `public_html/downloads/_p0744b6d4.php`
- `public_html/gibranlp_site/api/_p82575fe0.php`
- `public_html/en/blog/_p9ca1ccb2.php`
- `public_html/api/_p4596f511.php`
- `public_html/api/_p2acebf08.php`
- `public_html/blog/_pcf638cf4.php`
- `public_html/blog/_p9b2c0641.php`

Available HTTPS access logs contain 14 HTTP 200 responses to other random `_p????????.php` paths on November 16–17. Those paths are absent from the inventory. Rewrite fallback can also produce HTTP 200; execution and attribution are not established.

## Verification and scope

- Inspected 11,350 PHP-like files and PHP configuration, plus 20,341 static/image/text files of at most 3 MB.
- No additional file matched the checked eval/decode or direct request-to-command execution signatures. This does not establish absence of all malware.
- WordPress core verification passed using official checksums; plugins, themes and database contents have not been comprehensively verified against trusted originals.
- Four authorized SSH keys match the four named public keys in the account; ownership of those keys still depends on owner confirmation.
- Cron contains Moodle and Igor commerce jobs; no obvious malicious command was observed.
- Existing October 29 quarantine remains unreadable (mode 000); permissions were preserved.
- Mail, credential directories, dependency vendor directories, large files and archives were excluded from content scanning. The initial broad regex scan disconnected (exit 255); focused PHP and lightweight static scans completed (exit 0).

## Follow-up

Confirm marker-file provenance with the hosting provider, quarantine unexplained markers, and investigate the original write-access path. Full remediation also needs trusted plugin/theme comparisons, database inspection, and review of account access.
