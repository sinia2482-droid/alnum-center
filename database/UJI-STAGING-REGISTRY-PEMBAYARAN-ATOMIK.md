# Uji Staging Registry Pembayaran Atomik dan Snapshot Komisi

**Status: rancangan pengujian; belum dijalankan.** SQL pendamping adalah alnum-center-atomic-payment-registry.sql. Jangan jalankan pada produksi.

## Tujuan dan batas
Registry ini menyimpan snapshot tarif saat order dan satu event per cicilan Shop/Nutrition. Fungsi memproses cicilan dengan row lock pada snapshot order, sehingga cicilan berbeda untuk order sama diproses serial. Lapisan ini belum terhubung ke tabel payout/ledger lama, belum menangani refund, dan belum mengaktifkan provider pembayaran.

## Prasyarat staging
- Backup database staging.
- Pastikan SQL identitas admin dan struktur Supabase Auth yang dipakai proyek sudah benar.
- Jalankan migrasi hanya pada proyek staging terpisah.
- Panggil RPC hanya melalui Edge Function server-side dengan service-role secret di environment server; jangan pernah mengirim secret ke browser.
- Edge Function harus memverifikasi signature/status provider dan mencocokkan order, unit, nominal, mata uang, serta identitas pembayaran dari data server sebelum RPC.
- Snapshot dibuat ketika order diterima/terkonfirmasi, bukan dikirim dari nilai yang dapat diubah browser.

## Skenario wajib
| Uji | Langkah | Hasil wajib |
|---|---|---|
| Snapshot pertama | Daftarkan order Shop Rp1.000.000, tarif 20% | Cap komisi Rp200.000 |
| Snapshot ulang identik | Daftarkan parameter sama | Mengembalikan ID snapshot yang sama |
| Snapshot konflik | ID order sama, nominal/mitra/tarif berbeda | Ditolak |
| Cicilan 1 | Verifikasi Rp300.000 | ALNUM Rp60.000; mitra Rp240.000 |
| Retry cicilan 1 | Kirim payment ID + payload sama | duplicate=true; tidak ada alokasi tambahan |
| Replay konflik | Payment ID sama, nominal/order/hash berbeda | Ditolak |
| Cicilan 2 | Verifikasi Rp200.000 | ALNUM Rp40.000; mitra Rp160.000 |
| Cicilan akhir | Verifikasi sisa Rp500.000 | ALNUM Rp100.000; mitra Rp400.000 |
| Lebih bayar | Setelah total Rp1 juta, kirim Rp1 | Ditolak; tidak ada event/alokasi terkonfirmasi |
| Paralel | Dua payment ID berbeda untuk order sama, jalankan bersamaan | Total diterima dan komisi sama dengan target kumulatif; tidak melewati cap |
| Unit tertukar | Snapshot Shop, kirim event Nutrition | Ditolak |
| Browser anon/auth | Panggil RPC tanpa service role | Ditolak |
| Rollback | Paksa kegagalan insert allocation setelah event | Tidak ada event parsial karena satu transaksi DB |
| Provider event ganda | Provider event ID sama untuk payment ID lain | Ditolak oleh unique index |
| Payout | Coba gunakan alokasi pada panel payout lama | Belum didukung; harus menunggu adapter payout yang direview |

## Contoh angka yang harus cocok
Untuk order Rp1.000.000, tarif 20%:
- Cicilan Rp300.000: ALNUM Rp60.000, mitra Rp240.000.
- Cicilan Rp200.000: ALNUM Rp40.000, mitra Rp160.000.
- Cicilan Rp500.000: ALNUM Rp100.000, mitra Rp400.000.
- Total: Rp1.000.000; ALNUM Rp200.000; mitra Rp800.000.

## Keterbatasan dan tindak lanjut
1. Jika RPC menolak overpayment dengan exception, seluruh transaksi termasuk audit di dalam RPC akan rollback. Edge Function harus mencatat kasus review secara terpisah setelah RPC gagal, atau fungsi diubah untuk mengembalikan status hold.
2. Registry belum dihubungkan ke alnum_commission_transactions karena constraint ledger lama memaksa komisi per baris = gross × rate dan belum mendukung pembulatan kumulatif/selisih cicilan akhir. Adapter dan perubahan constraint harus direview terpisah.
3. Refund, reversal setelah payout, dan rekonsiliasi provider belum dibuat.
4. SQL ini belum divalidasi terhadap schema Supabase live dan belum dijalankan pada PostgreSQL staging.
