# Panduan Mengaktifkan WhatsApp Business ALNUM CENTER

Panduan ini mengaktifkan penerimaan pesan dan media WhatsApp Cloud API ke inbox dan Galeri Kegiatan ALNUM CENTER. Kode di repositori belum berarti webhook sudah aktif; langkah konfigurasi di bawah tetap diperlukan.

## 1. Siapkan tabel dan bucket di Supabase

1. Buka proyek Supabase ALNUM CENTER.
2. Masuk ke **SQL Editor**.
3. Buka file `database/alnum-whatsapp-inbox.sql` dari repositori ini.
4. Jalankan seluruh SQL satu kali.
5. Pastikan tabel `public.alnum_whatsapp_messages` dan bucket privat `alnum-media` tersedia.

SQL ini hanya membuat inbox WhatsApp dan bucket media; tidak mengubah tabel siswa atau keuangan.

## 2. Atur secrets Edge Function

Di terminal yang sudah terhubung ke proyek Supabase, atur secrets berikut (isi nilai dari akun Meta dan proyek Supabase sendiri):

```sh
supabase secrets set WHATSAPP_VERIFY_TOKEN="BUAT_TOKEN_ACAK_SENDIRI"
supabase secrets set WHATSAPP_APP_SECRET="APP_SECRET_DARI_META"
supabase secrets set WHATSAPP_ACCESS_TOKEN="ACCESS_TOKEN_WHATSAPP_CLOUD_API"
supabase secrets set WHATSAPP_PHONE_NUMBER_ID="PHONE_NUMBER_ID_DARI_META"
supabase secrets set WHATSAPP_GRAPH_VERSION="v26.0"
```

Supabase menyediakan `SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` untuk Edge Functions. Jangan pernah menaruh service-role key di `index.html`, aplikasi HP, atau membagikannya melalui chat.

## 3. Deploy Edge Function

Dari folder utama repositori yang sudah dihubungkan ke proyek Supabase:

```sh
supabase functions deploy whatsapp-webhook
```

Konfigurasi `supabase/config.toml` sudah menetapkan `verify_jwt = false` untuk fungsi ini karena panggilan webhook berasal dari Meta. Validasi tanda tangan Meta tetap dilakukan di kode fungsi menggunakan `WHATSAPP_APP_SECRET`.

## 4. Daftarkan callback di Meta

Di aplikasi Meta yang memiliki produk WhatsApp:

- Callback URL: `https://pqjfnridfyhxrysqcywz.supabase.co/functions/v1/whatsapp-webhook`
- Verify token: gunakan nilai yang sama persis dengan `WHATSAPP_VERIFY_TOKEN`.
- Pilih field webhook **messages** dan selesaikan verifikasi callback.
- Pastikan nomor WhatsApp Business/API yang dipakai adalah nomor yang sesuai dengan `WHATSAPP_PHONE_NUMBER_ID`.

## 5. Uji alur

1. Kirim pesan teks ke nomor WhatsApp Business.
2. Kirim satu foto dengan keterangan program, misalnya **SMART**, **CERIA**, **CALISTUNG**, **MATH**, atau **ENGLISH**.
3. Buka ALNUM CENTER sebagai pengelola dan periksa inbox WhatsApp serta Galeri Kegiatan.
4. Uji dari HP dan komputer. Media disimpan di bucket privat dan aplikasi membuat signed URL saat menampilkan arsip.

## Catatan penting

- Foto/video yang diterima webhook akan diarahkan ke Galeri Kegiatan. Keterangan yang memuat nama program membantu memilih kategori; jika tidak ada petunjuk program, media masuk kategori ALNUM CENTER.
- Batas bucket dan fungsi saat ini 20 MB per file.
- Pesan WhatsApp dan media baru akan masuk otomatis setelah SQL, secrets, deployment, dan callback Meta benar-benar dikonfigurasi.
- Jangan mengirim access token, app secret, atau service-role key kepada siapa pun.
