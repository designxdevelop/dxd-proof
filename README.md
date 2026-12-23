# DXD Proof

Mark up screenshots on your iPhone or iPad, add a note to each one, and paste the whole review into your coding agent’s chat. Free, with no account.

<p>
  <img src="Store/iPhone/01-Map.png" width="260" alt="A trail map open in DXD Proof on iPhone. The start of the trail is circled in red, with a note to make the pin larger and label it “Start”.">
  <img src="Store/iPhone/03-Export.png" width="260" alt="The export screen on iPhone. Three numbered trail guide screens sit side by side in one image, above a Copy review button.">
</p>

DXD Proof is coming to the App Store. Until then, you can [build it yourself](#build-and-test). See [how to use it](https://designxdevelop.com/proof/) and the [privacy policy](https://designxdevelop.com/proof/privacy/).

It’s built with SwiftUI, PhotosUI and PencilKit for iOS and iPadOS 17 or later, with no backend and no third-party dependencies.

## Review a set of screenshots

1. Take screenshots as usual, then choose **Choose photos** in Proof. Tap them in review order. **Browse files** imports images from Files and uses the filenames as titles.
2. Tap the review name to rename the stack. Select a thumbnail and edit its title and note. Use **…** to reorder or remove the selected image.
3. Draw with Apple Pencil or a finger. Pinch to zoom, pan with two fingers, and use the diagonal arrows to fit the image. Undo and redo apply to the current canvas. Switching images keeps the ink but starts a fresh undo history.
4. Tap **Export → Copy review**. Paste the image into your coding agent’s chat. On a nearby Mac with Universal Clipboard set up, use ⌘V right away. Inspect the attachment before sending.
5. Use the **Proof** menu to start another review or reopen a saved one. Reviews stay on that device. Removing a screenshot from Proof leaves the source in Photos or Files untouched.

## Export choices

- **Copy review** puts a JPEG on the system clipboard. It includes the review title, numbered screenshots, ink, titles and notes. Up to 12 images fit on one sheet. For 5–12 images, **Larger details** switches to pages of four. Longer stacks use pages automatically. Paste each page before copying the next.
- **Copy notes** replaces the clipboard with editable Markdown for the whole review. Paste any previously copied image first. Both copy actions allow cross-device transfer and set a 10-minute local expiration. The cross-device transfer window can be shorter.
- **Share files** creates a numbered JPEG per screenshot with markup and a matching Review.md. Use AirDrop or Save to Files, then attach the files in the thread. This preserves more detail and works without Universal Clipboard.

Proof works with any coding agent that accepts images or Markdown. You choose what to paste or share. The app normalizes images to a maximum long edge of 4,096 pixels. Titles allow 70 characters and each note allows 500. If a review includes sensitive content, inspect the export before sharing. A translucent highlighter does not redact text.

## Build and test

Open `Proof.xcodeproj` in Xcode (tested with 27.3), select the shared **Proof** scheme, choose an iPhone or iPad simulator and run. Use **Product → Test** to run the tests. From the command line, substitute an installed simulator name:

```sh
xcodebuild -project Proof.xcodeproj -scheme Proof \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' test
```

To run it on your own iPhone or iPad, choose your team and a unique bundle identifier under **Signing & Capabilities**. Apple Pencil alignment after zooming, pasting on a nearby Mac and AirDrop need real hardware to check.

## App Store listing

The listing text and screenshots are in `Store/`. The trail guide in the screenshots is made up. `Store/Fixtures.swift` draws it and stays out of the app target. To retake the screenshots, build a separate simulator copy with that file included and initialize the library with `try makeStoreLibrary()`.

## License

[MIT](LICENSE). Copyright © 2026 Design X Develop LLC.
