# Decor Lens

A Flutter app for the office Christmas competition. Point the phone camera at a
decoration and a card appears over the camera view showing what it is made of,
with the recycled and reused materials highlighted.

Categories: Bay Decoration, Handmade Christmas Craft, Snowman and Eco-Friendly
Christmas Tree.

## How it works

1. **Add the decorations.** The app starts with four placeholder entries from
   `assets/decorations/decorations.json`. Edit them in the app (Decorations,
   pick one, pencil icon) or add new ones.
2. **Teach the camera.** Open a decoration, tap **Teach the camera**, stand in
   front of the real thing and save about six shots from different angles and
   distances.
3. **Scan.** Back on the camera screen, point at the decoration. The card
   shows its name, team, materials and how many of them are recycled.

Recognition runs fully on the phone. A small MobileNet V3 model turns each
camera frame into a "fingerprint", and the app shows the decoration whose
taught shots have the closest fingerprint. There is nothing to train and no
server.

### Why this approach

- AR image tracking (ARCore / ARKit) only locks on to flat, detailed pictures
  such as posters. Trees, snowmen and bays are 3D and often plain, so it
  would rarely recognise them.
- A custom-trained classifier needs dozens of photos per decoration and a
  training step every time something changes.
- Fingerprint matching works for 3D objects from a handful of shots taken on
  the spot. The trade-off is that the info card sits over the camera view
  rather than being pinned to the object in 3D, and two decorations that look
  very alike can be confused. Teach more shots, or adjust `lib/config.dart`,
  if that happens.

## Things to know

- Edits and taught shots are stored on the phone they were made on. Sharing
  them between phones (for example through Supabase) is not built yet.
- To ship reference photos with the app instead, put them in
  `assets/decorations/photos/` and list the file names under `photos` in
  `decorations.json`.
- Recognition sensitivity lives in `lib/config.dart`.

## Build

```
flutter pub get
flutter test
flutter build apk --release
```

Every pull request also builds an APK in GitHub Actions. Download it from the
run's **Artifacts** section (`decor-lens-apk`).

Android 8.0 (API 26) or newer is required. The iOS project is included but has
not been run on a device yet.

## Credits

The embedding model is MobileNet V3 Small from Google's MediaPipe image
embedder (Apache 2.0).
