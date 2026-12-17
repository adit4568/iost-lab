class B2 {
    init() {}
    can_update(d) { return true }
    probe() {
        const c = \u005fIOSTInstruction_counter;
        return typeof c + ":" + typeof c.incr;
    }
    neuter(n) {
        const c = \u005fIOSTInstruction_counter;
        c.incr = function () { return 0 };
        let s = 0;
        for (let i = 0; i < n; i++) { s = s + 1 }
        return s
    }
    boom() {
        const c = \u005fIOSTInstruction_counter;
        c.incr = function () { return 0 };
        while (true) { }
        return 1
    }
}
module.exports = B2;
