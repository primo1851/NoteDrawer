# App icon

Draft icon for Grimoire: an open notebook in warm paper on plum, with calligraphy guides and broad-nib ink. The flourish and lines are swept with a flat nib held at 35 degrees, so they have the thick and thin strokes of a broad pen.

Regenerate after editing `make_svg.py`:

```sh
python3 make_svg.py icon.svg
node render.js "$PWD/icon.svg" "$PWD/icon-1024.png" 1024   # needs Playwright with Chromium
python3 -c "from PIL import Image; Image.open('icon-1024.png').convert('RGB').save('icon-1024.png')"
cp icon-1024.png ../../Grimoire.swiftpm/Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
```

The PNG must be 1024 by 1024, opaque RGB, with square corners; iOS applies the rounded mask.
