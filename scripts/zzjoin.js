class JoinProbe {
    init() {}
    can_update(d) { return true }

    // Array(n).join(sep): gas charges 1 + n (+0.2n for ctor) but output is (n-1)*sepLen chars
    jb(n, sepLen) {
        let sep = "y".repeat(sepLen);
        let a = new Array(n);
        let s = a.join(sep);
        return s.length;
    }
}
module.exports = JoinProbe;
