# locus.nitorel.com landing

Statik, bağımlılıksız tanıtım sitesi ve yasal/güvenlik/keşif sayfaları (`public/index.html`, `/gizlilik`, `/kullanim-sartlari`, `/cerez-politikasi`, `/guvenlik`, `/lisans`, `404.html`, `robots.txt`, `sitemap.xml`, `llms.txt`, `llms-full.txt`, `security.txt`, `manifest.webmanifest`, `version.json`, `og-image.png` + `fonts/` + `img/`). Derleme gerektirmez.

- Tasarım dili `nitorel.surf` ile uyumlu (sıcak kâğıt-mürekkep tuval, Night Edition koyu tema geçişi, Fraunces / Inter / Outfit / JetBrains Mono, dokunsal butonlar, paylaşılan Nitorel kapsül header ve footer).
- Marka rengi Locus maskotu (kobalt mavi) ve `colors.toml` (lavanta `#B8A3FF` + Night Edition `#0A0D14`) paletinden gelir.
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
