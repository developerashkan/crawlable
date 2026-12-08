## 0.1.0

First release.

- `dart run crawlable build`: builds the web app, opens every route in headless Chrome, and writes each one as semantic HTML next to the app, with title, description, canonical URL, Open Graph, Twitter cards and JSON-LD.
- Follows links to find routes, honours redirects, skips `noIndex` pages in the sitemap.
- Writes `sitemap.xml`, `robots.txt` and a `404.html` app shell.
- Works for sites served from a subfolder (`--base-href`).
- Checks each page: missing title or description, no `<h1>`, duplicate titles, thin content, hash URLs.
- `Seo.page`, `Seo.heading`, `Seo.link`, `Seo.image`, `Seo.region`, `Seo.html`, `Seo.skip`.
- `Crawlable.track` makes the prerenderer wait for data to load.
- Works with CanvasKit and `--wasm` (skwasm) builds; CI prerenders both.
- Right-to-left pages get `dir="rtl"`; text field values are never written.
