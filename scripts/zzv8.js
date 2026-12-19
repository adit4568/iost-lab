class V8Probe {
    init() {}
    can_update(d) { return true }

    // deep nesting JSON.parse (nested arrays)
    jp(n) {
        let s = "[".repeat(n) + "]".repeat(n);
        let o = JSON.parse(s);
        return "ok" + (o.length);
    }

    // sort of n strings
    so(n) {
        let a = [];
        for (let i = 0; i < n; i++) { a.push("x" + (n - i)); }
        a.sort();
        return "" + a.length;
    }

    // string concat loop
    rc(n) {
        let s = "";
        for (let i = 0; i < n; i++) { s += "a"; }
        return "" + s.length;
    }

    // split + join heavy
    sj(n) {
        let s = "a".repeat(n);
        let a = s.split("");
        return "" + a.join("").length;
    }
}
module.exports = V8Probe;
