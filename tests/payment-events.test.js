/* Run with: node tests/payment-events.test.js */
'use strict';
const assert = require('node:assert/strict');
const P = require('../drafts/alnum-payment-events.js');

assert.throws(() => P.createPaymentEvent({unit:'shop',paymentId:'p1',sourceType:'shop_order',sourceId:'o1',amountIdr:100.5}), /bilangan bulat/);
assert.equal(P.createPaymentEvent({
  unit:'kids',paymentId:'p2',sourceType:'student_fee',sourceId:'fee-1',
  studentId:'student-1',periodKey:'2026-12',amountIdr:30000
}).verificationStatus, 'recorded_unverified');
assert.throws(() => P.validateAgainstRemaining(12000,10000), /melebihi sisa/);
assert.equal(P.validateAgainstRemaining(10000,10000),10000);
assert.deepEqual(P.allocateCumulativeCommission({
  cumulativeVerifiedGrossIdr:50000,rateAtSale:20,
  commissionCapIdr:20000,commissionAlreadyRecognizedIdr:0
}),{cumulativeTargetIdr:10000,commissionForThisEventIdr:10000});
assert.deepEqual(P.allocateCumulativeCommission({
  cumulativeVerifiedGrossIdr:100000,rateAtSale:20,
  commissionCapIdr:20000,commissionAlreadyRecognizedIdr:10000
}),{cumulativeTargetIdr:20000,commissionForThisEventIdr:10000});

// A zero-rate agreement is valid and must allocate zero commission.
assert.deepEqual(P.allocateCumulativeCommission({
  cumulativeVerifiedGrossIdr:50000,rateAtSale:0,
  commissionCapIdr:0,commissionAlreadyRecognizedIdr:0
}),{cumulativeTargetIdr:0,commissionForThisEventIdr:0});

const event=P.createPaymentEvent({
  unit:'shop',paymentId:'p3',sourceType:'shop_order',sourceId:'o3',
  orderId:'o3',amountIdr:5000,providerPaymentId:'provider-p3',
  providerEventId:'provider-e3'
});
assert.equal(P.classifyDuplicate(event,event),'duplicate_same_payload');
assert.equal(P.classifyDuplicate(event,{...event,amountIdr:6000}),'duplicate_conflict');
assert.equal(P.classifyDuplicate(event,{...event,orderId:'different-order'}),'duplicate_conflict');
assert.equal(P.classifyDuplicate(event,{...event,providerPaymentId:'different-provider-payment'}),'duplicate_conflict');
assert.equal(P.classifyDuplicate(event,{...event,providerEventId:'different-provider-event'}),'duplicate_conflict');
assert.throws(() => P.createPaymentEvent({
  unit:'nutrition',paymentId:'p4',sourceType:'nutrition_order',sourceId:'o4',
  amountIdr:1000,verificationStatus:'verified'
}), /wajib memiliki waktu/);
console.log('Payment event draft tests passed.');
