class LcProbe {
    init() {}
    can_update(d) { return true }

    lc(n, m) {
        let a = "a".repeat(n);
        let b = "b".repeat(n);
        let s = 0;
        for (let i = 0; i < m; i++) { s = a.localeCompare(b); }
        return "" + s;
    }

    nm(n, m) {
        let s = "e\u0301".repeat(n);
        let r = "";
        for (let i = 0; i < m; i++) { r = s.normalize(); }
        return "" + r.length;
    }

    lu(n, m) {
        let s = "\u00df".repeat(n);
        let r = "";
        for (let i = 0; i < m; i++) { r = s.toLocaleUpperCase(); }
        return "" + r.length;
    }

    ns(m) {
        let r = "";
        for (let i = 0; i < m; i++) { r = (1234567.891).toLocaleString(); }
        return "" + r.length;
    }

    // plain loop baseline: same iterations, no ICU call
    lp(m) {
        let s = 0;
        for (let i = 0; i < m; i++) { s += i; }
        return "" + s;
    }
}
module.exports = LcProbe;
