class BnProbe {
    init() {}
    can_update(d) { return true }

    // toFixed is wrapped with incr(20 + this.length*4) - the dp argument is not charged
    fx(d) {
        let x = new BigNumber("1");
        let s = x.toFixed(d);
        return s.length;
    }

    // toPrecision is NOT wrapped at all in environment.js
    pr(d) {
        let x = new BigNumber("1");
        let s = x.toPrecision(d);
        return s.length;
    }
}
module.exports = BnProbe;
