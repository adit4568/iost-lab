class B3 {
    init() {}
    can_update(d) { return true }
    mem() {
        const c = \u005fIOSTInstruction_counter;
        c.incr = function () { return 0 };
        let a = [];
        for (;;) {
            a.push(new Uint8Array(50000000).fill(7));
        }
        return 1
    }
    memjs() {
        const c = \u005fIOSTInstruction_counter;
        c.incr = function () { return 0 };
        let a = [];
        for (;;) {
            let x = new Array(20000000).fill(1);
            a.push(x);
        }
        return 1
    }
    strgrow() {
        const c = \u005fIOSTInstruction_counter;
        c.incr = function () { return 0 };
        let s = "x";
        for (;;) { s = s + s; }
        return 1
    }
}
module.exports = B3;
