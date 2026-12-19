class JoinProbe2 {
    init() {}
    can_update(d) { return true }

    // keep k strings alive at once. each = (n-1)*s chars for ~ (1.2n + 0.1s) gas
    jbk(n, s, k) {
        let arr = [];
        let total = 0;
        for (let i = 0; i < k; i++) {
            let sep = "y".repeat(s);
            let a = new Array(n);
            let x = a.join(sep);
            total += x.length;
            arr.push(x);
        }
        return total;
    }
}
module.exports = JoinProbe2;
