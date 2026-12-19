class JoinProbe3 {
    init() {}
    can_update(d) { return true }

    // one join, return immediately (no following incr call)
    jb1(n, s) {
        let sep = "y".repeat(s);
        let a = new Array(n);
        let x = a.join(sep);
        return x.length;
    }

    // two joins kept alive
    jb2(n, s) {
        let sep = "y".repeat(s);
        let a = new Array(n);
        let x = a.join(sep);
        let y = a.join(sep);
        return x.length + y.length;
    }

    // three joins kept alive
    jb3(n, s) {
        let sep = "y".repeat(s);
        let a = new Array(n);
        let x = a.join(sep);
        let y = a.join(sep);
        let z = a.join(sep);
        return x.length + y.length + z.length;
    }
}
module.exports = JoinProbe3;
