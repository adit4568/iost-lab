class B {
  init() {}
  boom() {
    storage.put("leak", "written-by-failed-call");
    throw new Error("boom");
  }
  good() {
    storage.put("good", "ok");
    return "ok";
  }
}
module.exports = B;
