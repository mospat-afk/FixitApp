# Google Play store listing

Ready to upload in the Play Console (Grow > Store presence > Main store listing).

| File | Play Console field | Size |
|---|---|---|
| `icon-512.png` | App icon | 512 × 512 PNG |
| `feature-graphic.png` | Feature graphic | 1024 × 500 PNG |
| `screenshots/phone-1.png` to `phone-8.png` | Phone screenshots, in this order | 1080 × 1920 PNG |
| `title.txt` | App name (30 characters at most) | |
| `short-description.txt` | Short description (80 at most) | |
| `full-description.txt` | Full description (4,000 at most) | |

The screenshots are the real Flutter app, captured from the demo build with sample providers in Gaborone.
Also needed in the Play Console: category (House & Home), "Contains ads" (yes), the content rating questionnaire,
the data safety form, a public privacy policy link, and your developer name and contact details.

The app icon comes from `app/branding/` (icon.svg is the master); `app/tool/icons.sh` puts it on the generated platform folders.
