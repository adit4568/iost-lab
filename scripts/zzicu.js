class IcuProbe {
    init() {}
    can_update(d) { return true }

    ok() { return "ok"; }

    // Number.prototype.toLocaleString is not stripped by environment.js
    nls() { return (1).toLocaleString(); }
}
module.exports = IcuProbe;
