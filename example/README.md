# crawlable example: Sunday Bakery

A small Flutter web site, in English and Persian (right-to-left), that shows
`crawlable` prerendering every route to HTML.

```sh
flutter pub get
dart run crawlable build
```

Then open `build/web/menu/index.html` in an editor: the menu is there as
headings, links and a list, with its own title, description, Open Graph tags
and JSON-LD. Serve `build/web` with any static server to see that the Flutter
app still runs as before.

What it covers:

- `Seo.page` per route, plus a site-wide one for `siteName`, `locale` and the
  preview image
- `Seo.heading`, `Seo.link`, `Seo.region` (`nav`, `main`, `footer`, `ul`, `li`,
  `article`) and `Seo.skip`
- a page whose data loads asynchronously, awaited with `Crawlable.track`
- a right-to-left page (`/fa`)
- a redirect (`/old-menu` to `/menu`), which is followed and not written
- settings in `crawlable.yaml`
