class Fill {
    init() {}
    can_update(d) { return true }
    fillMap(key, n, payer) {
        for (let i = 0; i < n; i++) {
            storage.mapPut(key, "f" + i, "val-" + i + "-abcdefghij0123456789", payer);
        }
        return n
    }
    fillKV(n, payer) {
        for (let i = 0; i < n; i++) {
            storage.put("k" + i, "val-" + i + "-abcdefghij0123456789", payer);
        }
        return n
    }
}
module.exports = Fill;
