# ALNUM CENTER · Checklist Uji Panel Keuangan Pusat

Dokumen ini untuk pengujian sebelum perubahan panel Keuangan digabung ke halaman utama. Panel dan SQL masih berupa persiapan; checklist ini bukan bukti bahwa Supabase produksi sudah berubah.

## Prasyarat
- Cadangkan data aplikasi dan database sebelum penerapan.
- Pastikan migration identitas/admin pusat dan commission ledger sudah ditinjau serta diterapkan pada lingkungan uji.
- Daftarkan UUID akun pengelola yang benar pada roster admin pusat.
- Terapkan `database/alnum-center-finance-views.sql` setelah ledger tersedia.
- Gunakan akun uji non-admin dan akun admin terpisah. Jangan menaruh service-role key di browser.

## Pemeriksaan database
Jalankan sebagai pengelola database di lingkungan uji:

```sql
select table_name
from information_schema.views
where table_schema = 'public'
  and table_name in (
    'alnum_finance_unit_summary',
    'alnum_finance_monthly_summary'
  )
order by table_name;

select grantee, table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public'
  and table_name in (
    'alnum_finance_unit_summary',
    'alnum_finance_monthly_summary'
  )
order by table_name, grantee, privilege_type;
```

Hasil yang diharapkan:
- Kedua view tersedia.
- `authenticated` memiliki SELECT; `anon` dan `public` tidak.
- View menggunakan `security_invoker = true`, sehingga RLS tabel ledger tetap berlaku.
- Akun authenticated non-admin tidak menerima baris ledger; akun admin pusat dapat membaca ringkasan.

## Uji antarmuka
1. Buka menu Keuangan sebagai pengelola yang sudah login.
2. Pastikan panel Buku Besar Keuangan Pusat muncul di bawah statistik keuangan lokal.
3. Jika view belum diterapkan, panel menampilkan pesan yang menjelaskan prasyarat; halaman Keuangan lokal tetap berjalan.
4. Setelah view tersedia, tekan **Muat Ringkasan Pusat**. Cocokkan jumlah dan total dengan query langsung yang difilter `transaction_status = 'confirmed'`.
5. Pastikan transaksi `cancelled`, `refunded`, dan `reversed` tidak ikut dihitung.
6. Pastikan rekap bulanan hanya memuat maksimal 24 baris terbaru.
7. Uji akun non-admin: tidak boleh melihat data keuangan pusat.
8. Uji mode offline/koneksi gagal: pesan gagal tampil, tanpa menghapus atau mengubah catatan lokal.

## Perlindungan data dan batasan
- Panel ini hanya membaca view; tidak membuat transaksi, pembayaran, komisi, atau pencairan.
- Data lama di localStorage dan tabel transaksi yang sudah ada tidak diimpor otomatis ke ledger.
- Angka pada panel pusat tidak boleh dijumlahkan lagi dengan statistik lokal karena keduanya adalah sumber data terpisah sampai proses migrasi dan rekonsiliasi resmi selesai.
- Status payout pada ledger harus diperbarui hanya setelah bukti transfer diverifikasi. Sebelum produksi, audit konsistensi antara `payout_status` dan `alnum_commission_payout_items` agar label "sudah dibayar" benar-benar sesuai alokasi pembayaran.
- Jika salah satu pengujian gagal, jangan gabungkan PR dan jangan aktifkan sinkronisasi tulis.
