package main

import (
	"fmt"

	"github.com/iost-official/go-iost/v3/account"
	"github.com/iost-official/go-iost/v3/common"
	"github.com/iost-official/go-iost/v3/crypto"
)

func main() {
	kp, err := account.NewKeyPair(nil, crypto.NewAlgorithm("ed25519"))
	if err != nil {
		panic(err)
	}
	fmt.Println("sec:", common.Base58Encode(kp.Seckey))
	fmt.Println("pub:", kp.ReadablePubkey())
}
