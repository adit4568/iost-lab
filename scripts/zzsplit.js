class SplitProbe {
    init() {}
    can_update(d) { return true }

    // split after the gas charge already exceeds the limit: does the native call still run?
    s1(n) {
        let s = "x".repeat(n);
        let a = s.split("");
        return a.length;
    }

    // 536 MB string (built cheap via join, F18) then split("") -> huge array
    s2(n, m) {
        let sep = "y".repeat(m);
        let arr = new Array(n);
        let big = arr.join(sep);
        let a = big.split("");
        return a.length;
    }
}
module.exports = SplitProbe;
