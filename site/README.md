# locus.nitorel.com landing

Statik, bağımlılıksız tanıtım sitesi ve yasal/güvenlik/keşif sayfaları (`public/index.html`, `/gizlilik`, `/kullanim-sartlari`, `/cerez-politikasi`, `/guvenlik`, `/lisans`, `404.html`, `robots.txt`, `sitemap.xml`, `llms.txt`, `llms-full.txt`, `security.txt`, `manifest.webmanifest`, `version.json`, `og-image.png` + `fonts/` + `img/`). Derleme gerektirmez.

- Tasarımın merkezi canlı sahnelerdir: tek koyu tema, Outfit başlıklar, Inter metin, paylaşılan Nitorel footer.
- Vurgu rengi seçili sahneden gelir (`bridge/scenes.json` ile aynı renkler).
- `public/media/` sahnelerin web sürümleridir (1440x810 döngü, 1920x1080 sabit). Kaynak: `backgrounds/`. Worker paketine gömülür ve videolar byte range desteğiyle sunulur. Sıkıştırılmış paket 10 MB sınırının altında kalmalıdır.
- Yazı tipleri kendi sunucusundan servis edilir; Google Fonts veya üçüncü taraf izleyici yoktur.

## Yerel önizleme ve test

```bash
node --test site/tests/landing.test.mjs
python3 -m http.server 8787 --directory site/public
```

## Yayın (ayrı onay gerektirir)

Worker `nitorel-locus-web`, özel alan adı `locus.nitorel.com`:

```bash
cd site && npx wrangler deploy
```
