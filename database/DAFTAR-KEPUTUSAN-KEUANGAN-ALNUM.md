# Daftar Keputusan Keuangan ALNUM CENTER

Status: daftar kebijakan untuk implementasi. Keputusan yang belum ditetapkan tidak boleh diasumsikan oleh kode produksi.

## Keputusan yang sudah ditetapkan

| Topik | Keputusan | Status |
|---|---|---|
| Komisi ALNUM SHOP | Acuan awal 20% ALNUM / 80% mitra; dapat disesuaikan sesuai kesepakatan produk/mitra | Ditetapkan sebagai acuan |
| Komisi ALNUM NUTRITION | Acuan awal 20% ALNUM / 80% mitra; dapat disesuaikan sesuai kesepakatan produk/mitra | Ditetapkan sebagai acuan |
| Waktu pengakuan komisi cicilan Shop/Nutrition | Proporsional pada setiap cicilan yang berhasil diterima dan diverifikasi (opsi A) | Ditetapkan |
| Pendapatan platform dari transaksi mitra | Hanya bagian komisi ALNUM yang menjadi pendapatan ALNUM; bagian mitra dicatat sebagai hak mitra | Ditetapkan |
| Keamanan pembayaran | Browser tidak boleh menjadi sumber verifikasi pembayaran; verifikasi harus dilakukan di server tepercaya | Ketentuan teknis wajib |
| Data historis | Tidak boleh dihapus, ditimpa, atau diimpor ulang tanpa backup, rekonsiliasi, dan persetujuan | Ketentuan teknis wajib |

## Padrão profissional adotado para o desenho interno

Por orientação do gestor para seguir o modelo mais profissional, o sistema deve usar como baseline a **Kebijakan Akuntansi Manajemen Empat Unit**:

- **KIDS direto:** pendaftaran/iuran recebidas e verificadas são receita bruta KIDS; honor tutor mensal e custos de aula são registrados separadamente como despesas. Tutor mensal não recebe comissão automática.
- **DIGITAL direto:** print/scan/typing são receita de serviço ALNUM; papel, tinta e outros custos são separados.
- **DIGITAL provider:** valor vendido, custo/modal provider e margem ALNUM aparecem em campos separados.
- **DIGITAL mitra:** somente comissão/fee ALNUM é receita da plataforma; parte do parceiro é obrigação a pagar.
- **SHOP/NUTRITION:** manter 20:80 como referência inicial para produtos de parceiros e reconhecer comissão proporcional por cada prestação efetivamente recebida e verificada.

Esse baseline é regra de projeto e relatório interno. Não altera histórico, não executa migração e não substitui revisão contábil/fiscal antes de relatórios oficiais.

Documento de referência: [KEBIJAKAN-AKUNTANSI-MANAJEMEN-4-UNIT.md](KEBIJAKAN-AKUNTANSI-MANAJEMEN-4-UNIT.md).

## Decisões externas ainda necessárias

1. **Provedor de pagamento:** escolher gateway/QRIS após comparar taxas, liquidação, webhook, sandbox e documentação.
2. **Fonte de verdade da migração histórica:** aprovar a origem por tipo de transação (DB app, comprovante, relatório provider ou settlement).
3. **Modelo de contrato para classes KIDS com mitra**, caso existam; o padrão de aula direta não deve ser aplicado automaticamente a classes terceirizadas.

### 3. Penyedia pembayaran
Belum ditentukan penyedia QRIS/payment gateway. Pemilihan harus mempertimbangkan biaya, pencairan ke rekening, dukungan webhook, verifikasi tanda tangan, sandbox, laporan settlement, dan dokumentasi API.

### 4. Sumber data utama saat migrasi
Sebelum backfill, pengelola perlu menyetujui sumber kebenaran untuk setiap jenis data: DB aplikasi, bukti penerimaan manual, laporan provider, atau dokumen settlement. Tidak semua sumber boleh saling menggantikan.

## Aturan implementasi

1. Jangan menebak atau mengisi keputusan yang masih kosong.
2. Simpan tanggal efektif, pihak yang menyetujui, unit, produk/layanan, dan versi tarif untuk setiap kesepakatan komisi.
3. Perubahan kebijakan berlaku ke depan kecuali ada persetujuan tertulis untuk koreksi historis.
4. Jangan mengubah data produksi atau menjalankan backfill sebelum keputusan, backup, rekonsiliasi, dan uji staging selesai.
5. Setiap laporan harus memisahkan omzet pesanan, pembayaran diterima, pendapatan ALNUM, hak mitra, biaya operasional, refund, dan pencairan.
