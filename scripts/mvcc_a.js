class A {
  init() {}
  tryboom(bid) {
    var caught = "";
    try {
      blockchain.call(bid, "boom", []);
    } catch (e) {
      caught = String(e);
    }
    storage.put("aftercatch", caught.length > 0 ? "caught" : "nocatch");
    return caught;
  }
}
module.exports = A;
