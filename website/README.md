# FixIt Connect website

A plain, fast website with no cookies, tracking or outside code. It needs no server.

1. Fill in `config.json` (company name, phone, WhatsApp and so on). Anything empty shows on the site as a highlighted gap.
2. Run `node website/build.js`. The finished site is `website/dist/`: upload that folder to any web host.
3. When an attorney has approved the legal pages, set `legalReviewed` to `true`. The draft banners go away. Once nothing is missing either, search engines can find the site.
4. Set `coverLive` to `true` only when a licensed insurer has agreed FixIt Protect.

Words are in `src/pages/`, colours and layout in `src/site.css`. The services list comes from the app's own engine (`backend/core.js`).
Forms write a message that the visitor sends by WhatsApp or email. The website stores nothing.
`website/dist-preview/` is the same site in one page, for private previews.
