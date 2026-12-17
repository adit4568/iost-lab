class Bypass {
    init() {}
    can_update(d) { return true }
    ctrl(n) {
        let s = 0;
        for (let i = 0; i < n; i++) { s = s + 1 }
        return s
    }
    neuter(n) {
        const g = Function("return this")();
        const c = g["_IOSTInst" + "ruction_counter"];
        c.incr = function () { return 0 };
        let s = 0;
        for (let i = 0; i < n; i++) { s = s + 1 }
        return s
    }
    evalNeuter(n) {
        eval("_IOSTInst" + "ruction_counter.incr = function(){return 0}");
        let s = 0;
        for (let i = 0; i < n; i++) { s = s + 1 }
        return s
    }
    infinite() {
        const g = Function("return this")();
        const c = g["_IOSTInst" + "ruction_counter"];
        c.incr = function () { return 0 };
        while (true) { }
        return 1
    }
}
module.exports = Bypass;
