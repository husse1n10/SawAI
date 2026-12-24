# Privacy checks (O4)

Made by `tool/privacy_check.py` on sdk_gphone64_x86_64, Android 14, with made-up records.

| Area | Check | Holds | Measured |
|---|---|---|---|
| Scan | finds all six records in an unencrypted database | yes | 6 of 6 |
| Storage | no record readable in any file (after three days of drives) | yes | 6 files, 0.2 MB |
| Storage | the database is encrypted | yes | SQLCipher 4.10.0 community, no SQLite header, 8.00 bits per byte of 8 |
| Storage | deleted rows are overwritten | yes | secure_delete = 1 |
| Network | private mode sends nothing, with every online function on and used | yes | 0 requests arrived; Android counted 0 bytes sent by the app |
| Scan | Android’s count goes up once requests are allowed | yes | 7208 bytes |
| Network | no request carries a place name or a position finer than 100 m | yes | 18 requests read |
| Network | the driver sees every request in Privacy | yes | 18 listed, 18 sent |
| Logs | nothing personal in Android’s log after every kind of failure | yes | 3789 lines from all apps, 8 of them SawAI’s errors |
| Scan | finds the records in an export, which is plain text on purpose | yes | ./cache/sawai_export/sawai_fixes.csv, ./cache/sawai_export/sawai_stays.csv, ./cache/sawai_export/sawai_places.csv |
| Storage | no record readable in any file (after the export was cleared) | yes | 11 files, 0.2 MB |
| Storage | no record readable in any file (after “Delete all trip data”) | yes | 12 files, 0.2 MB |
| Backups | Android refuses to back the app up | yes | Package app.sawai.sawai with result: Backup is not allowed |
| Release | asks for no permission it doesn’t need | yes | 10 permissions, each with a reason in this script |
| Release | no backups, no debugging, no unencrypted traffic allowed in the manifest | yes | {"allowBackup": "false"} |
| Release | Android 12 and later is told to leave everything out as well | yes | data_extraction_rules.xml |
| Release | other apps can only open its screen | yes | MainActivity; ProfileInstallReceiver (needs DUMP) |
| Release | no key inside | yes | 60 MB searched |
