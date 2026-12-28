# Uji Pengamanan Pencairan Komisi ALNUM CENTER

**Status: rencana uji untuk staging; belum dijalankan pada database produksi.**

Jalankan hanya pada proyek Supabase staging atau salinan database setelah backup. Gunakan nominal uji kecil dan akun pengujian. Jangan memakai data siswa/pelanggan nyata.

## Prasyarat
- `alnum-center-identity-access.sql` dan bootstrap admin sudah diuji.
- `alnum-center-commission-ledger.sql` sudah diterapkan di staging.
- `alnum-center-payout-guardrails.sql` diterapkan setelah ledger.
- Akun admin dan non-admin tersedia untuk uji RLS.
- Seluruh transaksi uji diberi kode sumber unik dengan awalan `TEST-PAYOUT-`.

## Skenario wajib

| Skenario | Langkah | Hasil yang diharapkan |
|---|---|---|
| Payout parsial | Hak mitra Rp100.000; payout Rp40.000 dengan alokasi Rp40.000; tandai paid dengan referensi transfer | Berhasil; laporan paid Rp40.000 dan sisa Rp60.000 |
| Pelunasan sisa | Payout kedua Rp60.000; alokasi Rp60.000; tandai paid | Berhasil; total paid Rp100.000 dan sisa Rp0 |
| Alokasi berlebih | Coba alokasikan tambahan Rp1 pada hak Rp100.000 yang sudah dialokasikan penuh | Ditolak |
| Payout kurang alokasi | Payout Rp50.000 tetapi item hanya Rp40.000; ubah status ke paid | Ditolak |
| Referensi kosong | Alokasi penuh, tetapi payment_reference kosong | Ditolak |
| Salah penerima | Payout milik mitra A dialokasikan ke transaksi mitra B | Ditolak |
| Payout melebihi hak | Buat payout Rp110.000 untuk hak Rp100.000 | Item lebih Rp10.000 ditolak |
| Payout paid diubah | Coba ubah nominal, penerima, atau status payout paid | Ditolak |
| Item payout paid diubah/dihapus | Coba update/delete item dari payout paid | Ditolak |
| Payout dibatalkan | Batalkan payout draft/approved dan buat payout baru untuk hak yang sama | Alokasi pada payout cancelled tidak dihitung; payout baru dapat dibuat sesuai sisa hak |
| Transaksi non-confirmed | Coba alokasikan transaksi cancelled/refunded/reversed | Ditolak |
| Dua permintaan bersamaan | Dua sesi mencoba mengalokasikan sisa hak yang sama secara bersamaan | Tidak boleh ada total alokasi aktif yang melampaui hak |
| Akses non-admin | Login sebagai pengguna non-admin dan coba baca/tulis tabel serta view | Ditolak oleh grants/RLS |
| Pengiriman event berulang | Server mengirim event sumber yang sama dua kali | Satu baris komisi saja; event kedua tidak menggandakan pendapatan |

## Pemeriksaan rekonsiliasi

Setelah semua skenario, pastikan untuk setiap transaksi confirmed:

- Total item payout non-cancelled tidak melebihi `beneficiary_amount`.
- Total item pada payout paid sama dengan `payout.amount`.
- Total yang dilaporkan sebagai dibayar sama dengan jumlah item pada payout berstatus paid.
- Payout cancelled tidak masuk jumlah dibayar.
- `payout_status` pada transaksi tidak menjadi satu-satunya sumber kebenaran pembayaran; gunakan alokasi item dan status payout.
- Jumlah transaksi uji tidak bercampur dengan laporan produksi.

## Catatan teknis sebelum produksi

Trigger adalah perlindungan tambahan, bukan pengganti backend tepercaya. Pastikan hanya alur admin yang terotorisasi dapat membuat/mengubah payout. Evaluasi juga prosedur koreksi payout paid: jangan mengubah riwayat pembayaran; buat proses reversal/koreksi yang tercatat dan disetujui. Setelah uji, hapus data uji hanya dari staging.
