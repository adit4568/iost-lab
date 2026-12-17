class Billing {
  init() {}
  bill(payer) {
    var k = "bill-" + blockchain.transaction.hash;
    storage.put(k, "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef", payer);
  }
  billmap(payer) {
    storage.mapPut("mm" + blockchain.transaction.hash, payer, "0123456789abcdef0123456789abcdef", payer);
  }
}
module.exports = Billing;
