# Audit Alur Pembayaran Aplikasi — Temuan Kode dan Urutan Perbaikan

**Branch:** `feature/central-finance-readonly-panel`  
**Status:** audit kode; rekomendasi perubahan. Belum mengubah `admin.html` atau data pengguna.

## 1. Temuan aktual

### Pembayaran ALNUM KIDS
Fungsi `addPayment()` saat ini menampilkan pilihan nama siswa dari `DB.students.map(s => s.name)`, lalu menyimpan:
`{id, student, kind, month, amount, date}`.

Implikasi:
- relasi pembayaran menggunakan nama siswa, bukan ID siswa stabil;
- belum ada status verifikasi, petugas verifikasi, atau referensi bukti;
- nilai nominal memakai `min:0`, sehingga nilai nol dapat lolos dari batas formulir jika validasi callback tidak ditambahkan;
- periode disimpan dalam `month`, belum dinormalisasi ke `periodKey`.

### Pembayaran pesanan SHOP, DIGITAL service, NUTRITION
Fungsi `receiveOrderPayment(table,i)`:
- menemukan order dari ID lokal;
- menghitung sisa tagihan dari `total - paidAmount`;
- memakai `Math.min(remaining, inputAmount)`, sehingga nominal lebih besar dari sisa tagihan diam-diam dipotong;
- memperbarui `paidAmount` dan `paymentStatus`;
- memanggil `syncPartnerCommission(table,o)`;
- menambahkan receipt berisi `id,date,business,orderNo,customer,amount,method`.

Implikasi:
- receipt belum menyimpan `orderId` eksplisit;
- belum ada `paymentId` dengan identitas yang dikhususkan sebagai event pembayaran;
- tidak ada status verifikasi atau referensi bukti;
- nominal lebih bayar tidak disimpan atau ditandai untuk pemeriksaan.

### Komisi SHOP/NUTRITION
Fungsi `syncPartnerCommission(table,order)` saat ini hanya menghitung komisi jika:
- mitra tersedia dan statusnya Disetujui;
- order berstatus Selesai;
- paymentStatus berstatus Lunas.

Jika syarat tidak terpenuhi, `commissionAmount` diatur menjadi nol. Fungsi ini juga dipanggil ketika status order berubah. Karena itu, perilaku sekarang **belum sesuai** dengan keputusan pengelola bahwa komisi diakui proporsional pada setiap cicilan terverifikasi. Jangan menganggap komisi yang terlihat saat ini sebagai ledger final.

### Riwayat pembayaran
`buildReceiptHistory()` mengelompokkan receipt menggunakan nama tabel dan nomor order, lalu membuat baris selisih sintetis dari `paidAmount - receiptTotal`. Ini membantu tampilan, tetapi bukan event pembayaran independen dan tidak dapat dijadikan bukti transaksi baru saat migrasi.

### ID lokal
Helper `id()` saat ini memakai `Date.now()+Math.random()`. Ini ID lokal aplikasi, bukan pengganti UUID/event ID yang dibuat server untuk idempotensi dan integrasi provider.

## 2. Perubahan aman yang harus dikerjakan lebih dahulu

Tahap A — kompatibilitas lokal:
1. Buat helper pembentuk receipt baru yang menambahkan `paymentId`, `orderId`, `unit`, `currency:'IDR'`, `verificationStatus:'recorded_unverified'`, `createdAt`, `createdBy` bila identitas tersedia, dan `evidenceReference` bila diisi.
2. Pertahankan semua field lama (`id,date,business,orderNo,customer,amount,method`) agar layar lama tetap bekerja.
3. Tambahkan `studentId` dan `periodKey` pada pembayaran KIDS baru; pertahankan `student` dan `month` untuk kompatibilitas.
4. Receipt lama yang tidak mempunyai status verifikasi harus diperlakukan sebagai `legacy_unreviewed`, bukan otomatis verified.
5. Jangan melakukan bulk rewrite atas seluruh localStorage/DB pada tahap ini.

Tahap B — validasi dan verifikasi:
1. Ganti pemotongan nominal berlebih dengan penolakan yang jelas; minta pengelola membetulkan jumlah atau catat kelebihan sebagai kasus review terpisah setelah rancangan overpayment disetujui.
2. Pisahkan tombol/aksi “Catat penerimaan” dari “Verifikasi penerimaan”.
3. Tunai: verifikasi admin setelah uang benar-benar diterima dan nomor kuitansi internal dicatat.
4. Transfer: verifikasi setelah pencocokan mutasi rekening.
5. QRIS/provider: verifikasi dari data settlement/provider; screenshot saja bukan bukti final bila status settlement belum diketahui.
6. Simpan petugas, waktu, metode verifikasi, dan rujukan bukti dalam audit trail.

Tahap C — ledger server:
1. Buat order commission snapshot immutable.
2. Buat payment registry dan fungsi server atomik dengan row lock.
3. Hitung target komisi kumulatif dari total pembayaran verified dan cap order; cicilan terakhir menyesuaikan pembulatan.
4. Idempotensi provider event/payment ID dan konflik payload.
5. Refund/reversal sebagai event terpisah.
6. Jalankan tes staging, rekonsiliasi, dan mode baca-saja sebelum panel keuangan memakai ledger sebagai angka resmi internal.

## 3. Batas perubahan

- Jangan mengubah data siswa, pesanan, kuitansi, atau saldo historis.
- Jangan menghapus atau mengganti field lama selama transisi.
- Jangan menampilkan receipt lama sebagai verified.
- Jangan memicu komisi hanya dari perubahan status order.
- Jangan memanggil fungsi ledger service-role dari browser.
- Jangan mengaktifkan webhook atau gateway pembayaran sebelum kredensial provider dan endpoint server aman tersedia.

## 4. Uji penerimaan sebelum rilis

- Pembayaran KIDS terhubung ke studentId yang benar, termasuk jika dua siswa memiliki nama sama.
- Cicilan KIDS untuk satu periode tidak tertukar dengan periode lain.
- Receipt pesanan memiliki orderId yang tepat dan tetap tampil di riwayat lama.
- Nominal lebih bayar tidak dipotong diam-diam.
- Receipt baru tetap unverified sampai diverifikasi.
- Perubahan status Selesai tidak menciptakan komisi.
- Komisi Shop/Nutrition per cicilan verified akumulatif tidak melampaui cap.
- Retry webhook tidak menggandakan penerimaan/komisi.
- Refund menghasilkan reversal yang bisa diaudit.
- Data lama tetap utuh dan ditandai perlu rekonsiliasi.

## 5. Keputusan operasional yang diasumsikan untuk rancangan

Rancangan menggunakan verifikasi manual oleh pengelola untuk uang tunai setelah penerimaan fisik dan nomor kuitansi internal dicatat; transfer dicocokkan dengan mutasi; QRIS/provider diverifikasi dari settlement/provider. Ini adalah asumsi kerja pada dokumen desain, bukan perubahan status transaksi lama dan bukan aktivasi otomatis.
