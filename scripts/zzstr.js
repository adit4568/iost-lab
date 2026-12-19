class StrProbe {
    init() {}
    can_update(d) { return true }

    // allocate one huge string (V8 repeat is charged only AFTER it returns)
    rep(n) {
        let s = "x".repeat(n);
        return s.length;
    }

    // allocate c huge strings, keep them alive
    loop(c, n) {
        let a = [];
        for (let i = 0; i < c; i++) {
            a.push("x".repeat(n));
        }
        return a.length;
    }
}
module.exports = StrProbe;
