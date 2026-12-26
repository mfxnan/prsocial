# prsocial (rekonstruksi Python)

Rekonstruksi Python murni dari modul Cython `pr_social_tui` dan
`pr_social_follow` hasil reverse engineering statis. Ini bukan source asli;
bagian yang tidak dapat dipastikan dari analisis statis ditandai
`RECONSTRUCTION-UNCERTAIN` di kode dan dirinci di `RECONSTRUCTION_NOTES.md`.

## Menjalankan

```bash
pip install -r requirements.txt
python run.py            # TUI
python run.py --debug    # TUI + logging detail
```

Mode CLI core:

```bash
python pr_social_follow.py --probe     # cek cookie + sample task
python pr_social_follow.py --dry-run   # simulasi tanpa aksi
```

## Logging

Log detail ditulis ke `pr_social_debug.log` (rotasi 2 MB × 5) dan seluruh
log sesi ditampilkan di terminal saat program berhenti. Cookie/token
teredaksi otomatis dari log. Opsi: `--log-file PATH`,
`--no-show-log-on-exit`, env `PR_SOCIAL_LOG_LEVEL`.

## Catatan

- Jangan pernah commit `cookies.json`, folder `ig_cookies/`, atau file log;
  sudah dikecualikan lewat `.gitignore`.
- Tes offline: `python -m unittest tests_offline`
