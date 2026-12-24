# Open Shepherd privacy policy

Intelligent Iterations does not collect personal information, connection details, credentials, commands or terminal output through Open Shepherd. There is no ii sign-in, tracking, analytics service, advertising or hosted notification relay.

## On your device

The app encrypts settings and saved logins locally and excludes those files from backup. Its encryption key stays in the iOS device-only Keychain or Android Keystore. Saving a login is optional. Tap the trash icon and choose **Forget** to remove it and turn off automatic startup for that login. Trusted host fingerprints and other preferences remain. Files you import stay in their original location.

The app does not save a terminal transcript. Local alert destinations and session identifiers help reopen the right pane. Reply previews may be visible on your lock screen or in Notification Center. Choose **Completion only** to avoid showing replies or turn off the alerts.

The optional demo runs entirely on your device. Your messages stay in memory. **Notify me** schedules a sample response using a built-in message and a demo destination. Leaving the demo clears the session and cancels its notifications.

## Your network and server

When you ask to find nearby servers, the app uses local network service discovery to find nearby SSH services. SSH connects directly to the server you choose. A reachable server on a local network works without internet. Your server sees the connection and may log activity under its own policies. Commands you run can contact other services.

Open Herdr reads running session names over SSH. Mobile UI is on by default for new accounts. You can turn it off before connecting. When enabled, the app checks the foreground program and uses a bundled helper where available. The helper records a terminal registry on your server. Alerts use the same SSH connection to watch for completed turns. No other service receives those counters. Reply previews default to on when the helper is available. The helper reads the end of the matching Codex or Claude log on your server and sends up to 500 characters of the final reply to your device. The app stores a digest to avoid repeat alerts. A missing reply stays silent. Choose **Completion only** to skip log access and show the session, pane and turn number instead. Images you paste in the terminal or choose with the photo button go to the same server over SSH. The system photo picker gives the app only the photos you choose. Photos are sent without location or camera details. Images are saved in your account's cache folder, readable only by that account, and deleted after a day the next time you send an image. Optional Tailscale discovery reads peer and known-host information on that server. Neither feature sends that information to Intelligent Iterations.

## Background watch

When you start a watch on iOS 26 or later, Open Shepherd asks iOS for up to 15 minutes to keep checking the same SSH session. The system activity displays generic progress. No server address, credentials, pane contents or message text go into that activity. You can stop it at any time.

## Questions

Email support@intelligentiterations.com if you need help. Information you choose to include in an email is separate from app use. Please leave out credentials, hostnames and terminal output.
