class BnProbe {
    init() {}
    can_update(d) { return true }

    base() {
        let x = new BigNumber(1).dividedBy(3);
        return "" + x.toString().length;
    }

    dp(n) {
        BigNumber.config({DECIMAL_PLACES: n});
        let x = new BigNumber(1).dividedBy(3);
        return "" + x.toString().length;
    }

    reset() {
        BigNumber.config({DECIMAL_PLACES: 50});
        return "reset";
    }
}
module.exports = BnProbe;
