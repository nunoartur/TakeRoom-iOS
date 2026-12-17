# TakeRoom for iPhone

TakeRoom is a SwiftUI music library for iOS 17 and later. It starts empty and stores imported files on the device. It works independently of the TakeRoom website. The app contains no online sync, sample media, analytics, or account login.

## Build and install

1. Use a private GitHub repository and check your remaining included Actions usage in GitHub Settings under Billing. A push to main that includes app or build files starts one macOS job with a ten-minute timeout. A run can also be started in Actions under Build iPhone app. The timeout limits the job, but does not check your GitHub billing balance.
2. Open the successful workflow run and download TakeRoom-iPhone under Artifacts. Extract the ZIP to get TakeRoom.ipa. The workflow retains artifacts for seven days.
3. On Windows, use [Sideloadly](https://sideloadly.io/) to sign the IPA for your iPhone. Use your Apple account only in the signing app. Connect the phone over USB and follow the device prompts. Apple may require Developer Mode. Keep the same Apple account and app identifier for updates.
4. A free personal signature expires after seven days. Refresh before expiry. Keep backups before reinstalling, updating or deleting the app. Deleting the app can remove all local files.

On a Mac with Xcode 26 or newer installed and selected, run `bash Scripts/build.sh` in the project root. The script runs catalog tests on macOS and builds the device package at `build/TakeRoom.ipa`. It uses the iPhone SDK directly. The resulting package needs signing before installation. No signing certificates or Apple account details belong in the repository.

## Use

Create a project from the plus menu. Open the project and import a track from Files to assign it. Use the track menu to edit metadata, assign another project or share the audio file. Artwork can come from Photos. A track without its own cover uses its project cover.

Tap a track to play it. Tap the player above the tab bar for the waveform, playback controls, notes and lyrics. Removing a project leaves the tracks in the library. Deleting a track removes its imported copy.

## Version 1.1.1

The intro starts when the app becomes active. It also appears when returning from the background to the main interface with music stopped. Tap anywhere to skip it. Reduce Motion keeps the logo still. Open Library → palette icon → Preview intro to replay it in the chosen accent. The Show startup intro switch controls future launches. Tap Save to keep the setting.

## Version 1.1

Back up the TakeRoom folder before updating. Sign the new package with the same Apple account and bundle identifier used for 1.0, then install over the existing copy. Keep the existing app installed. Version 1.1 reads the original library and adds empty boards, tasks and voice notes. Opening the updated library in the older version and saving changes there can remove new information.

### Boards

Open Boards for Loose ideas, or choose a project and open its board. The board opens full screen and keeps your song playing. Pause or resume at the top and tap × to return to the mini player. Use the bottom bar to add photos, sticky notes, sketches, track references, web links and palettes. Drag a pin to position it, drag empty space to pan and pinch to zoom. Tap the viewfinder to fit everything on screen. Select a pin to change its size, rotation or caption, bring it to the front, play a linked song or remove it. Select the chain icon and tap a second pin to add or remove a connection. Deleting a project moves its pins to Loose ideas.

### Appearance

Controls use Liquid Glass on iOS 26 and later, with translucent materials on earlier versions. Open the palette button in Library for app settings and the optional intro animation. Automatic mode extracts colors from artwork on your device. The cover sets the background and the app lightens dark colors for readability. Tap a project or Now Playing cover to view its swatches and customize that palette. Tracks inherit the project choice unless you save a separate track palette. Select Use inherited palette to clear an override.

### Tasks

Open Tasks or the task list inside a project. Use the plus button to choose a category, due date, project or track. Add individual steps or start from a suggested checklist. Tap a task to edit or tick off steps, or tap its circle to complete or reopen all steps. Swipe to delete. Drop dates are planning entries only. TakeRoom does not schedule notifications, submit releases or buy ads.

### Voice notes

Open Voice notes from a track’s menu or Now Playing. Tap Record note and grant microphone access. Recording pauses your song. Tap Stop and save to keep the recording. The player remembers the song position for notes recorded on the current track. Tap the timestamp to listen from that point. Rename, share or delete recordings from the note menu. Replacing audio keeps the voice notes and clears their old timestamps. Deleting a track deletes its recordings and track pins.

## Backups

Keep your original recordings. To back up app data, close the app and copy the entire TakeRoom folder from On My iPhone in Files to another location. Keep Library.json and the media files together with their names unchanged. The JSON file maps titles and notes to the stored audio and artwork. Avoid editing these files directly.