class ObjProbe {
    init() {}
    can_update(d) { return true }

    // build object with n keys, then call Object.keys m times
    keys(n, m) {
        let o = {};
        for (let i = 0; i < n; i++) { o['k' + i] = i; }
        let t = 0;
        for (let j = 0; j < m; j++) { t += Object.keys(o).length; }
        return t;
    }

    // same but JSON.stringify (wrapper is commented out in environment.js)
    str(n, m) {
        let o = {};
        for (let i = 0; i < n; i++) { o['k' + i] = i; }
        let t = 0;
        for (let j = 0; j < m; j++) { t += JSON.stringify(o).length; }
        return t;
    }

    // control: same loop shape but pure property read of the object
    ctrl(n, m) {
        let o = {};
        for (let i = 0; i < n; i++) { o['k' + i] = i; }
        let t = 0;
        for (let j = 0; j < m; j++) { t += o['k0']; }
        return t;
    }
}
module.exports = ObjProbe;
