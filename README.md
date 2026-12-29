# MISI·KU

Panel misi Instagram: banyak bot sekaligus, tiap bot cookie dan proxy sendiri dari pool, feedback follow otomatis pindah ke tugas like.

## Cara jalan

Android: unduh APK dari [Release](https://github.com/mfxnan/prsocial/releases), install, tambah bot, tempel cookie, jalankan.

Termux:

```bash
git clone https://github.com/mfxnan/prsocial
cd prsocial
pip install -r requirements.txt
python run.py
```

Proxy pool (opsional): isi `proxies.txt`, satu baris satu proxy (`ip:port:user:pass`), lalu jalankan seperti biasa.
