class CvProbe {
    init() {}
    can_update(d) { return true }

    // baseline: build big string only (repeat charges 1 + len*0.1 after alloc)
    base(n) {
        let s = "z".repeat(n);
        return s.length;
    }

    // IOSTCrypto.verify(algo, msg, sig, pubkey):
    // goVerify charges len(msgBytes)+100 only. sig/pubkey are base58.Decode'd
    // (btcd base58: O(n^2) big.Int) before/without any gas charge.
    vf(n) {
        let sig = "z".repeat(n);
        let r = IOSTCrypto.verify("secp256k1", "abc", sig, "z");
        return "" + r;
    }

    // same but with huge pubkey as the uncharged blob
    vp(n) {
        let pub = "z".repeat(n);
        let r = IOSTCrypto.verify("secp256k1", "abc", "z", pub);
        return "" + r;
    }
}
module.exports = CvProbe;
