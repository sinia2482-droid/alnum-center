# Audit Penghubung Registry Cicilan ke Buku Besar dan Payout Lama

**Status: audit desain; belum mengubah SQL produksi atau data.** Dokumen ini menjelaskan mengapa registry cicilan atomik belum boleh langsung dimasukkan ke tabel komisi/payout lama.

## 1. Temuan struktur

Registry cicilan baru menghasilkan satu alokasi per payment ID dengan:
- nominal cicilan yang telah diverifikasi;
- komisi ALNUM pada cicilan tersebut (selisih target komisi kumulatif);
- hak mitra pada cicilan tersebut;
- total penerimaan kumulatif dan target komisi kumulatif.

Buku besar lama `alnum_commission_transactions` memiliki batasan:
- `alnum_amount = round(gross_amount * commission_rate / 100, 2)`;
- `alnum_amount + beneficiary_amount = gross_amount`;
- payout item hanya dapat menunjuk ke `commission_transaction_id` lama.

## 2. Ketidakcocokan yang tidak boleh disiasati

Jangan membuat transaksi ledger lama untuk setiap cicilan dengan tarif nominal 20% secara tetap. Cicilan terakhir dapat memiliki selisih pembulatan atau komisi yang telah mencapai cap. Tarif efektif cicilan itu bisa berbeda dari tarif saat order dibuat.

Jangan pula mengisi tarif efektif hasil pembagian komisi cicilan dengan angka perkiraan dua desimal. Kolom `commission_rate numeric(5,2)` mungkin tidak dapat merepresentasikan seluruh rasio integer rupiah secara tepat; constraint pembukuan dapat menolak baris atau menyebabkan perbedaan alokasi.

Jangan mengubah tarif snapshot order untuk menyesuaikan constraint ledger lama. Tarif perjanjian harus tetap menjadi fakta historis yang dibekukan saat order.

## 3. Bentuk adapter yang disarankan

Sebelum implementasi, pilih dan review salah satu desain berikut:

### Pilihan A — tabel entitlement khusus cicilan (direkomendasikan untuk review)

- Tambahkan relasi payout item yang dapat menunjuk ke entitlement cicilan baru, dengan foreign key dan aturan beneficiary yang ketat.
- Simpan nominal hak mitra per cicilan sebagai sumber payout yang otoritatif.
- Perbarui view keuangan agar menghitung komisi dari registry baru dan data legacy secara terpisah, dengan penanda sumber.
- Larang satu entitlement dibayar lebih dari nilai yang tersedia; gunakan row lock saat alokasi payout.
- Pertahankan `alnum_commission_transactions` untuk transaksi legacy/jenis transaksi yang memang sesuai kontraknya.

### Pilihan B — ledger kanonis baru

- Bentuk satu ledger pusat yang memiliki foreign key ke payment event dan allocation.
- Payout menunjuk ke entitlement kanonis, bukan mengasumsikan setiap komisi adalah persentase tetap dari gross cicilan.
- View keuangan membaca ledger kanonis dan legacy melalui union yang memiliki kunci sumber unik.
- Terapkan migrasi bertahap hanya setelah rekonsiliasi dan kontrol anti-duplikasi.

Pilihan final harus ditetapkan sebelum membuat migration. Jangan mengaktifkan dua sumber sebagai pendapatan bersamaan.

## 4. Kontrol wajib pada adapter

1. Satu payment event hanya boleh membuat satu entitlement.
2. Satu entitlement hanya boleh dialokasikan ke payout yang beneficiary-nya sama.
3. Total alokasi aktif tidak boleh melebihi entitlement.
4. Payout yang sudah paid tetap immutable; koreksi dilakukan melalui reversal/adjustment baru.
5. Pembayaran parsial mitra mengurangi saldo hanya sebesar transfer yang benar-benar dibuktikan.
6. Refund sebelum payout membalik entitlement sesuai kebijakan refund.
7. Refund setelah payout membuat saldo koreksi/receivable yang terlihat; tidak boleh menghapus payout atau membuat saldo negatif tersembunyi.
8. View keuangan harus menghindari penghitungan ganda antara registry, ledger lama, dan data historis.

## 5. Pengujian staging sebelum produksi

- Cicilan 1/2/akhir: total entitlement sama dengan target order.
- Cicilan akhir dengan pembulatan: tidak ada selisih rupiah.
- Tarif 0%, tarif 20%, dan tarif khusus.
- Cap komisi tercapai sebelum order lunas: komisi berikutnya nol, hak mitra tetap sebesar sisa cicilan.
- Dua admin membuat payout untuk entitlement sama secara bersamaan: hanya satu alokasi yang dapat berhasil.
- Payout parsial lalu payout lanjutan: jumlah seluruh transfer tidak melebihi entitlement.
- Refund sebelum dan sesudah payout: reversal tertaut ke payment asal.
- Retry event pembayaran: tidak membuat entitlement kedua.
- Rekonsiliasi seluruh total per order: penerimaan = komisi ALNUM + hak mitra.
- Dashboard: data legacy dan data baru tidak dijumlah dua kali.

## 6. Gerbang keputusan

Tidak ada migration produksi sampai:
- skema Supabase aktual diverifikasi;
- desain adapter dipilih;
- uji concurrency, payout, refund, dan rollback lulus pada staging;
- sumber angka dashboard disepakati;
- backup dan rencana pemulihan tersedia.

**Kesimpulan:** registry cicilan baru sudah memiliki rancangan alokasi atomik, tetapi belum boleh dianggap terhubung ke pencairan mitra. Adapter entitlement perlu dirancang secara eksplisit agar nominal cicilan, komisi kumulatif, payout, dan refund tetap konsisten.
