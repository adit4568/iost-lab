class Billing {
  init() {}
  bill(payer, nonce) {
    storage.put("bill-" + nonce, "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", payer);
  }
  billmap(payer, nonce) {
    storage.mapPut("mm" + nonce, payer, "0123456789abcdef0123456789abcdef", payer);
  }
}
module.exports = Billing;
