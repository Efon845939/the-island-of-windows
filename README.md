# The Island of Windows (Efon Dynamic Island)

Windows 10 ve Windows 11 için Python + PySide6 tabanlı, üst kenarda yüzen interaktif Dynamic Island widget'ı.

## Hızlı Çalıştırma (Windows)
1. Klasörü zipten çıkarın ve **`launch.bat`** dosyasına çift tıklayın (Python 3.11+ otomatik `.venv` kurup arka planda başlatır).
2. veya tek paket `.exe` derlemek için Windows bilgisayarda **`build_exe.bat`** çalıştırıp `dist\EfonDynamicIsland\EfonDynamicIsland.exe` oluşturun.

## Kısayollar ve Windows Çakışma Koruması
- **`Ctrl + Alt + Space`**: Adayı Aç / Uygulama Başlatıcı (Start Menu `.lnk` + Microsoft Store / UWP uygulamaları)
- **`Ctrl + Alt + .`**: Emoji, Klavye Kaomoji, Sticker & Animasyonlu GIF Menüsü (Windows panosuna kopyalar)
- **`Ctrl + Tab` / `Ctrl + Shift + Tab`** (Ada açıkken): Ada sekmeleri arası geçiş
- **`Win + .`**, **`Win + V`**, **`Win + Tab`**, **`Alt + Space`**, **`Alt + Tab`**, **`Ctrl + Alt + Tab`** ve **Windows Precision Touchpad 3-parmak hareketleri** asla yakalanmaz; Windows ile tam uyumludur.
- **Sistem Tepsisi (Tray İkonu)**: Sağ tık ile Ada, Yapay Zeka, Tarayıcı, Ayarlar, Yeniden Başlat ve Çıkış
- **Otomatik Windows `.exe` Derleme (GitHub Actions)**: Depoyu GitHub'a attığınızda [`.github/workflows/build-windows.yml`](.github/workflows/build-windows.yml) doğrudan Windows sunucuda `EfonDynamicIsland.exe` üretir. Ya da doğrudan Windows bilgisayarda `build_exe.bat` çalıştırabilirsiniz.
- **Windows Donanım Entegrasyonu**:
  - Windows Core Audio (hoparlör + mikrofon + uygulama bazlı ses karıştırıcı)
  - Ekran parlaklığı (WMI / DDC/CI / GDI fallback) & Koyu/Açık Mod
  - WinRT Medya Kontrolü (Spotify, YouTube, Tarayıcı oynat/duraklat/ileri/geri)
  - Akıllı Bağlam: Tam ekran oyun tespiti + YouTube Shorts/Twitch'i toplantı sanmayan Meetings modu
  - Sistem Koruyucusu (RAM / termal takip, işlem dondurma ve **unfreeze** geri alma)
  - Yerel Yapay Zeka (Ollama) + Dahili Çok Sekmeli Tarayıcı + PowerShell Otonom Modu
