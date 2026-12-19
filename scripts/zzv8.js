class V8Probe {
    init() {}
    can_update(d) { return true }

    // catastrophic backtracking regex on attacker string
    rx(n) {
        let s = "a".repeat(n) + "b";
        let r = /(a+)+$/.test(s);
        return "" + r;
    }

    // deep nesting JSON.parse
    jp(n) {
        let s = "[".repeat(n) + "]".repeat(n);
        try { JSON.parse(s); } catch (e) { return "err:" + (e && e.name); }
        return "ok";
    }

    // sort of n strings
    so(n) {
        let a = [];
        for (let i = 0; i < n; i++) { a.push("x" + (n - i)); }
        a.sort();
        return "" + a.length;
    }

    // benchmark: string concat
    rc(n) {
        let s = "";
        for (let i = 0; i < n; i++) { s += "a"; }
        return "" + s.length;
    }
}
module.exports = V8Probe;
