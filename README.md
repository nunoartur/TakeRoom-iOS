# TakeRoom for iPhone

TakeRoom is a SwiftUI music library for iOS 17 and later. It starts empty and stores imported files on the device. It works independently of the TakeRoom website. The app contains no online sync, sample media, analytics, or account login.

## Build and install

1. Use a private GitHub repository and check your remaining included Actions usage in GitHub Settings under Billing. A push to main that includes app or build files starts one macOS job with an eight-minute timeout. A run can also be started in Actions under Build iPhone app. The timeout limits the job, but does not check your GitHub billing balance.
2. Open the successful workflow run and download TakeRoom-iPhone under Artifacts. Extract the ZIP to get TakeRoom.ipa. The workflow retains artifacts for seven days.
3. On Windows, use [Sideloadly](https://sideloadly.io/) to sign the IPA for your iPhone. Use your Apple account only in the signing app. Connect the phone over USB and follow the device prompts. Apple may require Developer Mode. Keep the same Apple account and app identifier for updates.
4. A free personal signature expires after seven days. Refresh before expiry. Keep backups before reinstalling, updating or deleting the app. Deleting the app can remove all local files.

On a Mac with full Xcode installed and selected, run `bash Scripts/build.sh` in the project root. The script runs catalog tests on macOS and builds the device package at `build/TakeRoom.ipa`. It uses the iPhone SDK directly. The resulting package needs signing before installation. No signing certificates or Apple account details belong in the repository.

## Use

Create a project from the plus menu. Open the project and import a track from Files to assign it. Use the track menu to edit metadata, assign another project or share the audio file. Artwork can come from Photos. A track without its own cover uses its project cover.

Tap a track to play it. Tap the player above the tab bar for the waveform, playback controls, notes and lyrics. Removing a project leaves the tracks in the library. Deleting a track removes its imported copy.

## Backups

Keep your original recordings. To back up app data, close the app and copy the entire TakeRoom folder from On My iPhone in Files to another location. Keep Library.json and the media files together with their names unchanged. The JSON file maps titles and notes to the stored audio and artwork. Avoid editing these files directly.
