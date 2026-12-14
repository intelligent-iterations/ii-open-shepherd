# Security

Report vulnerabilities privately to security@intelligentiterations.com. Include the affected version, platform, reproduction steps and expected impact. Use a disposable account for reproductions. Remove credentials, hostnames, transcripts and notification contents from attachments.

## Trust boundaries

Verify the host fingerprint independently before accepting it. A server controls its own shell, agent reports, session labels and preview contents. Never treat an alert as proof that a command succeeded.

The default terminal lists sessions using the Herdr CLI and opens the selected session. When Mobile UI is on (the default for new connections), a full-screen program triggers a foreground check on the authenticated connection. Review the [read-only detection script](lib/data/ssh/herdr_direct.dart) and [bundled helper](host/relay_herdr.py). It runs with the privileges of the SSH account. New sessions with the helper show matching Codex or Claude replies by default. Choose completion-only alerts for shared devices or sensitive work. Delivered notifications are managed by your phone and can remain visible after a session ends.

## Saved logins

Open Shepherd uses AES-256-GCM with a fresh nonce on each write and authenticates the document type.

- On Android, the app keeps the encryption key in Android Keystore and writes encrypted files to its no-backup directory. Android backups are disabled in the manifest.
- On iOS, encrypted files live in a backup-excluded Application Support directory with complete file protection. The Keychain entry has synchronization disabled and uses `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.

Open Shepherd migrates earlier app preferences after verifying the encrypted copy. Existing backups made by earlier versions are outside its control.

Anyone who can use the unlocked app can tap a saved account to connect. Disable saving on shared phones. With startup enabled, opening the app can immediately sign in as the last saved user. The saved pin and the SSH server fingerprint must still match. Forgetting removes the saved credentials while retaining host trust and local Herdr preferences. Open Shepherd never fills the password field from saved credentials. It checks the saved fingerprint against the trusted pin before fetching a login and against the server during the SSH handshake. A live session holds credentials in memory for transport recovery.

Open Shepherd has no server that can recover passwords, revoke a host key or remotely erase a host's files.
