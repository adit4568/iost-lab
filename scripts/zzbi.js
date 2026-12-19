class BiProbe {
    init() {}

    has() {
        return typeof BigInt;
    }

    // baseline: number exponentiation
    fexp(n) {
        let r = 2 ** n;
        return "" + r;
    }

    // BigInt exponentiation via _IOSTBinaryOp '**' (charge: incr(3))
    bexp(n) {
        const a = BigInt(2);
        const b = BigInt(n);
        const r = a ** b;
        const s = r.toString();
        return s.length + "";
    }
}
module.exports = BiProbe;
