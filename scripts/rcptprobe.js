class RcptProbe {
    init() {}
    can_update(d) { return true }

    // emit `count` receipts each of `size` bytes
    rec(size, count) {
        let s = 'a'.repeat(size);
        for (let i = 0; i < count; i++) {
            blockchain.receipt(s);
        }
        return "ok";
    }
}
module.exports = RcptProbe;
