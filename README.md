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

## AR effects and 3D AR mode

**On the scan screen (works on every phone).** When a decoration is recognised, material labels float around it, snow and sparkles fall, and a bubble shows the eco headline. "How it was made" plays the raw materials turning into the piece. "Decorate" lets visitors place ornaments and take a photo to share. These are drawn over the camera and kept in place with the gyroscope; turn "Keep effects on the object" off in the sparkle menu if they drift, or use "Re-centre effects".

**3D AR mode (Android, needs Google Play Services for AR).** Open it with the cube button on a recognised decoration, "Open in 3D AR" on a decoration's page, or "3D ornaments" on the scan screen. ARCore tracks the room, so content stays put as you walk around.

1. Move the device slowly until it says a surface was found.
2. Pick a size, then tap the floor or table at the foot of the decoration. Material boards, the eco board and snowfall appear around it.
3. "How it was made" drops piles of the raw materials and flies them into the piece.
4. "Ornaments" places 3D models wherever you tap. There are 25 to choose from.
5. The camera button takes a photo you can share.

The camera cannot recognise decorations while 3D mode is open, so choose the decoration first.

**Labels and distance (3D AR).** With the size set to Auto, the label scene is sized from how far away you tap, so it fits the view from where you stand. Every label turns to face you and resizes as you walk closer or further away.

**Making-of photos.** On a decoration's page, "Add a photo" stores pictures of the team building it. They appear as a strip on the camera card, and in 3D AR the photo button stands them beside the decoration. They travel with the data file.

**Usability.** Visitor mode (sparkle menu) hides editing, teaching and deleting. "Not recognised? Choose it" picks a decoration by hand. A meter shows how close the camera is to a match. Teaching walks through six suggested shots. The speaker button silences everything. Deletes can be undone for a few seconds. Photos save to the gallery in one tap. In 3D AR a gold ring shows where things will land and "Place here" puts them there. Tablets can be used sideways.

**Two devices.** Decorations and taught shots live on the device. On the Decorations screen, the devices button sends everything as one file (Quick Share works well) and loads such a file on the other device.

**3D models.** `python3 tool/make_models.py` (needs numpy and Pillow) writes every model and its picker picture to `assets/models3d/`. To add an ornament, add a function there and a line in `lib/ar/models3d.dart`.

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
