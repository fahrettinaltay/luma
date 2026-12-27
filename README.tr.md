<p align="left">
  <img src="assets/icon.png" alt="Luma uygulama simgesi" width="76" />
</p>

# Luma

<p align="left">
  <a href="README.md">English</a> · <strong>Türkçe</strong>
</p>

[![macOS](https://img.shields.io/badge/macOS-13.0%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![CI](https://github.com/fahrettinaltay/luma/actions/workflows/ci.yml/badge.svg)](https://github.com/fahrettinaltay/luma/actions/workflows/ci.yml)
[![Lisans: MIT](https://img.shields.io/badge/Lisans-MIT-F43F5E.svg)](LICENSE)
[![GitHub Sponsors](https://img.shields.io/badge/Sponsor-GitHub-EA4AAA?logo=github-sponsors&logoColor=white)](https://github.com/sponsors/fahrettinaltay)
[![Buy Me a Coffee](https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Destek%20Ol-FFDD00?logo=buy-me-a-coffee&logoColor=000000)](https://buymeacoffee.com/fahrettinaltay)

**Luma**, Swift, AppKit, SwiftUI ve WebKit ile sıfırdan yazılmış; Electron yükü olmayan, albüm kapağı rengine göre parlayan cam (Frosted Glass) tasarımlı, hafif ve tamamen native bir macOS **YouTube Music** menü çubuğu oynatıcısıdır.

---

## Özellikler

- **İki Modlu Arayüz (Mini + Browse):** Günlük dinleme için şık, kompakt **Mini-Player** kullan; arama yapmak, playlist seçmek veya giriş yapmak istediğinde akıcı animasyonla tam **YouTube Music (`Browse`)** görünümüne geç — her iki modda da **Menü Çubuğuna Küçült (`−` / `⌘M`)** butonuyla pencereyi tek tıkla topla.
- **Kesintisiz Arka Plan Oynatma:** Kalıcı `WKWebView` motoru sayesinde Mini ve Browse arasında geçiş yaptığında ya da menü çubuğuna küçülttüğünde müzik hiç kesilmeden devam eder.
- **Dinamik Albüm Rengi & Frosted Glass:** Çalan şarkının kapağından baskın rengi çıkarır (`CIAreaAverage`) ve native `NSVisualEffectView` cam yüzeyini yumuşak bir ışık halesiyle aydınlatır.
- **Mac Medya Tuşları, AirPods & Control Center:** Tekil `MediaSession` akışı sayesinde Denetim Merkezi’nde çift kart oluşturmadan klavye medya tuşları (F7/F8/F9), AirPods dokunuşları ve Önceki/Sonraki parça kontrollerini sunar.
- **Pinlenebilir Yüzen Mini-Player:** Pin simgesine basarak Luma'yı tüm çalışma alanlarında (Spaces) üstte yüzen bir mini oynatıcıya dönüştür; ekranın istediğin yerine sürükle ve konumu otomatik hatırla.
- **Menü Çubuğunda Canlı Şarkı Adı:** İsteğe bağlı olarak menü çubuğunda `Şarkı · Sanatçı` bilgisini gösterir; sağ tık menüsüyle pencereyi açmadan bile şarkı değiştirmeni sağlar.
- **%100 Yerel ve Gizlilik Odaklı:** Doğrudan `music.youtube.com` ile native çerez deposu üzerinden çalışır; harici sunucu veya takip yoktur.

---

## Kurulum

### Gereksinimler
- macOS 13.0 (Ventura) veya üzeri
- Swift 5.9+ (Xcode Command Line Tools: `xcode-select --install`)

### Tek Komutla Kurulum (Önerilen)

```bash
git clone https://github.com/fahrettinaltay/luma.git
cd luma
./install.sh
```

Bu komut `Luma.app` uygulamasını release modunda derleyip `~/Applications/Luma.app` konumuna kurar, Mac açılışında otomatik başlaması için `LaunchAgent` kaydını oluşturur ve uygulamayı hemen başlatır.

### Giriş Yapmadan Önizleme (Demo Modu)

```bash
swift run Luma --demo
```

---

## Mimari

Luma, **SOLID** prensipleri ve Clean Architecture katmanlarına uygun modüler bir **Swift Package** olarak yapılandırılmıştır:

```text
Sources/
├── Luma/
│   └── LumaApp.swift                        # Composition Root (DI & Demo/Live seçimi)
└── LumaCore/
    ├── Domain/
    │   ├── PlaybackState.swift              # Değişmez oynatma modeli & Retina kapak iyileştirme
    │   └── Protocols.swift                  # Ayrıştırılmış protokoller (ISP & DIP)
    ├── Engine/
    │   ├── YouTubeMusicBridgeScript.swift   # Hafif JS MediaSession + DOM gözlemcisi
    │   ├── YouTubeMusicEngine.swift         # Kalıcı WKWebView oynatma motoru
    │   └── DemoMusicEngine.swift            # --demo ve birim testleri için deterministik motor
    ├── System/
    │   ├── ArtworkLoader.swift              # Görsel önbelleği & CIAreaAverage renk çıkarıcı
    │   ├── NowPlayingCoordinator.swift      # MPNowPlayingInfoCenter & MPRemoteCommandCenter
    │   ├── LumaPanelWindow.swift            # Menü altı popover & pinli yüzen NSPanel + geometri
    │   ├── LaunchAgentManager.swift         # macOS LaunchAgent yönetimi
    │   └── UserDefaultsPreferencesStore.swift
    └── Presentation/
        ├── PlayerViewModel.swift            # Reaktif oynatma ve tercih durumu
        ├── GlassBackdropView.swift          # Native NSVisualEffectView + ambient ışık halesi
        ├── WebViewContainer.swift           # Kalıcı WKWebView SwiftUI kapsayıcısı
        ├── MiniPlayerView.swift             # Frosted Glass Mini-Player arayüzü
        ├── LumaPopoverView.swift            # İki modlu kapsayıcı & cam üst bar
        ├── StatusBarController.swift        # Menü çubuğu ikonu, şarkı adı & sağ tık menüsü
        └── AppDelegate.swift                # Pencere geçiş animasyonları & dışarı tıklama yönetimi
Tests/
└── LumaTests/
    └── LumaCoreTests.swift                  # Swift Testing birim test paketi
```

### Testleri Çalıştırma

```bash
swift test --enable-swift-testing --disable-xctest
```

---

## Kaldırma

```bash
./uninstall.sh          # LaunchAgent'ı durdurur ve ~/Applications/Luma.app'i siler
./uninstall.sh --purge  # Logları ve kayıtlı tercihleri de temizler
```

---

## Destek Ol

**Luma** işini kolaylaştırıyorsa ve açık kaynak macOS araçlarının gelişmesine destek olmak istersen:

[![GitHub Sponsors](https://img.shields.io/badge/💖%20GitHub%20Sponsors-fahrettinaltay-EA4AAA?style=for-the-badge&logo=github-sponsors&logoColor=white)](https://github.com/sponsors/fahrettinaltay)
[![Buy Me a Coffee](https://img.shields.io/badge/☕%20Buy%20Me%20a%20Coffee-fahrettinaltay-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=000000)](https://buymeacoffee.com/fahrettinaltay)

---

## Lisans

MIT © 2026 [Fahrettin Altay](https://github.com/fahrettinaltay)
