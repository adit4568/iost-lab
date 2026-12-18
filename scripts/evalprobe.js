class EvalProbe {
    init() {}
    can_update(d) { return true }

    ctrl(n) {
        let s = 0;
        for (let i = 0; i < n; i++) { s = s + i; }
        return s;
    }

    ev(n) {
        let x = eval("1+2");
        return x;
    }

    evloop(n) {
        return eval("var s=0; for (var i=0;i<n;i++){s=s+i;} s");
    }
}
module.exports = EvalProbe;
