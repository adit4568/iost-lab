class CvProbe2 {
    init() {}
    can_update(d) { return true }

    base(n) {
        let s = "z".repeat(n);
        return s.length;
    }

    // one verify: gas charged should be base + (len("abc")+100) = base + 103
    vf(n) {
        let sig = "z".repeat(n);
        return "" + IOSTCrypto.verify("secp256k1", "abc", sig, "z");
    }

    // loop k verify calls with the same big sig (sig built once)
    vfl(n, k) {
        let sig = "z".repeat(n);
        let t = 0;
        for (let i = 0; i < k; i++) {
            t += IOSTCrypto.verify("secp256k1", "abc", sig, "z");
        }
        return "" + t;
    }

    vpl(n, k) {
        let pub = "z".repeat(n);
        let t = 0;
        for (let i = 0; i < k; i++) {
            t += IOSTCrypto.verify("secp256k1", "abc", "z", pub);
        }
        return "" + t;
    }
}
module.exports = CvProbe2;
