/* 
 * ALNUM CENTER — draft payment event helpers
 * Status: prototype only. This file is NOT imported by admin.html.
 * No production data is read or changed by this module.
 */
(function (root) {
  'use strict';

  const UNITS = new Set(['kids', 'shop', 'digital', 'nutrition']);
  const VERIFICATION = new Set([
    'recorded_unverified', 'verified', 'rejected', 'review_required',
    'refunded_partial', 'refunded_full', 'reversed'
  ]);

  function requirePositiveRupiah(value, fieldName) {
    const amount = Number(value);
    if (!Number.isSafeInteger(amount) || amount <= 0) {
      throw new Error((fieldName || 'Nominal') + ' harus berupa bilangan bulat rupiah lebih dari nol.');
    }
    return amount;
  }

  function createPaymentEvent(input) {
    if (!input || !UNITS.has(input.unit)) throw new Error('Unit ALNUM tidak valid.');
    if (!input.paymentId || !input.sourceId || !input.sourceType) {
      throw new Error('paymentId, sourceType, dan sourceId wajib tersedia.');
    }
    const amount = requirePositiveRupiah(input.amountIdr, 'Nominal pembayaran');
    const status = input.verificationStatus || 'recorded_unverified';
    if (!VERIFICATION.has(status)) throw new Error('Status verifikasi tidak dikenal.');
    if (status === 'verified' && (!input.verifiedAt || !input.verificationSource || !input.verifiedBy)) {
      throw new Error('Pembayaran verified wajib memiliki waktu, sumber, dan petugas verifikasi.');
    }
    return Object.freeze({
      paymentId: String(input.paymentId),
      unit: input.unit,
      sourceType: String(input.sourceType),
      sourceId: String(input.sourceId),
      orderId: input.orderId == null ? null : String(input.orderId),
      studentId: input.studentId == null ? null : String(input.studentId),
      periodKey: input.periodKey == null ? null : String(input.periodKey),
      amountIdr: amount,
      currency: 'IDR',
      method: String(input.method || 'Belum ditentukan'),
      verificationStatus: status,
      verificationSource: input.verificationSource || null,
      verifiedAt: input.verifiedAt || null,
      verifiedBy: input.verifiedBy || null,
      evidenceReference: input.evidenceReference || null,
      providerPaymentId: input.providerPaymentId || null,
      providerEventId: input.providerEventId || null,
      receivedAt: input.receivedAt || null,
      createdAt: input.createdAt || new Date().toISOString(),
      createdBy: input.createdBy || null,
      legacySourceId: input.legacySourceId || null
    });
  }

  // Reject an overpayment; never silently clamp it to the remaining balance.
  function validateAgainstRemaining(amountValue, remainingValue) {
    const amount = requirePositiveRupiah(amountValue, 'Nominal pembayaran');
    const remaining = Math.max(0, Number(remainingValue) || 0);
    if (!Number.isSafeInteger(remaining)) throw new Error('Sisa tagihan tidak valid.');
    if (remaining <= 0) throw new Error('Tagihan sudah lunas.');
    if (amount > remaining) {
      throw new Error('Nominal melebihi sisa tagihan. Catat selisih sebagai kasus pemeriksaan terpisah.');
    }
    return amount;
  }

  function requireNonNegativeRupiah(value, fieldName) {
    const amount = Number(value);
    if (!Number.isSafeInteger(amount) || amount < 0) {
      throw new Error((fieldName || 'Nominal') + ' harus berupa bilangan bulat rupiah nol atau lebih.');
    }
    return amount;
  }

  // Deterministic allocation: target cumulative commission minus prior recognized amount.
  // Caller MUST execute this calculation under a database row lock in production.
  function allocateCumulativeCommission(args) {
    const gross = requirePositiveRupiah(args.cumulativeVerifiedGrossIdr, 'Akumulasi pembayaran terverifikasi');
    const cap = requireNonNegativeRupiah(args.commissionCapIdr, 'Batas komisi order');
    const rate = Number(args.rateAtSale);
    const prior = Number(args.commissionAlreadyRecognizedIdr) || 0;
    if (!Number.isFinite(rate) || rate < 0 || rate > 100) throw new Error('Tarif komisi tidak valid.');
    if (!Number.isSafeInteger(prior) || prior < 0) throw new Error('Komisi yang sudah diakui tidak valid.');
    const target = Math.min(Math.round(gross * rate / 100), cap);
    if (prior > target) throw new Error('Komisi yang sudah diakui melebihi target kumulatif; perlu rekonsiliasi.');
    return Object.freeze({ cumulativeTargetIdr: target, commissionForThisEventIdr: target - prior });
  }

  // Compare the immutable financial identity, not mutable display/verification metadata.
  function classifyDuplicate(existing, incoming) {
    if (!existing || !incoming || existing.paymentId !== incoming.paymentId) return 'new_event';
    const same = existing.unit === incoming.unit &&
      existing.sourceType === incoming.sourceType &&
      existing.sourceId === incoming.sourceId &&
      existing.orderId === incoming.orderId &&
      existing.amountIdr === incoming.amountIdr &&
      existing.currency === incoming.currency &&
      existing.providerPaymentId === incoming.providerPaymentId &&
      existing.providerEventId === incoming.providerEventId;
    return same ? 'duplicate_same_payload' : 'duplicate_conflict';
  }

  const api = Object.freeze({
    createPaymentEvent,
    validateAgainstRemaining,
    allocateCumulativeCommission,
    classifyDuplicate
  });
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.AlnumPaymentEventDraft = api;
})(typeof globalThis !== 'undefined' ? globalThis : this);
