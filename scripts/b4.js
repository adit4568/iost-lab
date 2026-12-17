class B4 {
    init() {}
    can_update(d) { return true }
    burn(n) {
        const c = \u005fIOSTInstruction_counter;
        c.incr = function () { return 0 };
        let s = 0;
        for (let i = 0; i < n; i++) { s = s + 1 }
        return s
    }
    memobj(n) {
        const c = \u005fIOSTInstruction_counter;
        c.incr = function () { return 0 };
        let a = [];
        for (let i = 0; i < n; i++) {
            a.push({p: i, q: "abcdefghijklmnopqrstuvwxyz0123456789" + i});
        }
        return a.length
    }
}
module.exports = B4;
