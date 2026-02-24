# FiberSig

A Stacks smart contract that issues SIP-009 NFTs for individual fiber optic cable segments, binding immutable on-chain QA records to manufacturing telemetry at the unit level.

---

## Overview

FiberSig creates a permanent, tamper-proof provenance chain for physical fiber optic cable segments. Each segment is minted as a unique NFT keyed to its real-world segment identifier. A separate QA record — written once and never overwritten — stores manufacturing telemetry including attenuation, bandwidth, tensile strength, and jacket geometry. The result is a verifiable quality audit trail that travels with the asset on-chain.

---

## Features

- **SIP-009 compliant NFTs** — each physical cable segment is represented as a non-fungible token
- **Physical uniqueness enforcement** — a segment ID can only be minted once across the entire contract lifetime
- **Immutable QA records** — telemetry data is written exactly once per token and cannot be modified or deleted
- **Operator delegation** — the contract owner can approve additional principals to mint and record QA on their behalf
- **Transfer locking** — token owners can lock individual tokens to prevent transfers
- **Configurable base URI** — the metadata base URI is updatable by the contract owner
- **Reverse lookup** — query a token ID directly from a physical segment ID string
- **Convenience query** — fetch metadata, QA record, owner, and lock status in a single call

---

## Contract Functions

### SIP-009 Interface

#### `get-last-token-id`
```
() -> (ok uint)
```
Returns the ID of the most recently minted token.

---

#### `get-token-uri`
```
(token-id uint) -> (ok (optional (string-ascii 256)))
```
Returns the base URI for the given token if it exists, otherwise `none`.

---

#### `get-owner`
```
(token-id uint) -> (ok (optional principal))
```
Returns the current owner of the token.

---

#### `transfer`
```
(token-id uint) (sender principal) (recipient principal) -> (ok bool)
```
Transfers a token from `sender` to `recipient`. Caller must be `sender`. Fails if the token is transfer-locked.

---

### Minting

#### `mint-segment`
```
(segment-id    (string-ascii 64))
(batch-id      (string-ascii 32))
(length-m      uint)
(core-count    uint)
(wavelength-nm uint)
(recipient     principal)
-> (ok uint)
```
Mints a new fiber segment NFT to `recipient` and stores immutable metadata. Returns the new token ID.

- Caller must be the contract owner or an approved operator.
- `segment-id` must be unique; re-minting the same physical segment is rejected.
- `length-m` is scaled by 100 to represent two decimal places (e.g., `1050` = 10.50 m).
- `wavelength-nm` is the design wavelength in nanometers (e.g., `1310`, `1550`).

---

### QA Recording

#### `record-qa`
```
(token-id           uint)
(attenuation-db-km  uint)
(bandwidth-mhz-km   uint)
(tensile-strength-n uint)
(jacket-od-um       uint)
(pass               bool)
(grade              (string-ascii 16))
(notes              (string-ascii 256))
-> (ok bool)
```
Records manufacturing telemetry for a token. Callable once per token; subsequent calls are rejected.

- Caller must be the contract owner or an approved operator.
- `attenuation-db-km` is scaled by 1000 (e.g., `350` = 0.350 dB/km).
- `bandwidth-mhz-km` is scaled by 10.
- `grade` accepts standard fiber grades such as `"G.652.D"`, `"OM4"`, or `"OS2"`.
- The recording principal and Stacks block height are stored automatically.

---

### Operator Management

#### `set-operator`
```
(operator principal) (approved bool) -> (ok bool)
```
Grants or revokes operator status for a principal. Owner only.

---

#### `get-operator-status`
```
(operator principal) -> (ok bool)
```
Returns whether a principal is an approved operator.

---

### Transfer Lock

#### `set-transfer-lock`
```
(token-id uint) (locked bool) -> (ok bool)
```
Enables or disables the transfer lock on a token. Caller must be the current token owner.

---

#### `is-transfer-locked`
```
(token-id uint) -> (ok bool)
```
Returns the current lock state of a token.

---

### Admin

#### `set-base-uri`
```
(new-uri (string-ascii 256)) -> (ok bool)
```
Updates the base URI used for token metadata resolution. Owner only.

---

### Read-Only Queries

#### `get-token-metadata`
```
(token-id uint) -> (ok (optional { segment-id, batch-id, length-m, core-count, wavelength-nm, manufacture-block, minted-by }))
```
Returns the immutable metadata stored at mint time for the given token.

---

#### `get-qa-record`
```
(token-id uint) -> (ok (optional { attenuation-db-km, bandwidth-mhz-km, tensile-strength-n, jacket-od-um, pass, inspector, inspection-block, grade, notes }))
```
Returns the QA telemetry record for the given token.

---

#### `get-token-by-segment-id`
```
(segment-id (string-ascii 64)) -> (ok (optional uint))
```
Reverse lookup: resolves a physical segment ID string to its on-chain token ID.

---

#### `has-qa-record`
```
(token-id uint) -> (ok bool)
```
Returns `true` if a QA record has been recorded for the token.

---

#### `get-full-record`
```
(token-id uint) -> (ok { metadata, qa-record, owner, locked })
```
Convenience function that returns all data associated with a token in a single call.

---

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `ERR-NOT-OWNER` | Caller is not the contract owner |
| u101 | `ERR-NOT-AUTHORIZED` | Caller is not authorized for this action |
| u102 | `ERR-TOKEN-NOT-FOUND` | Token ID does not exist |
| u103 | `ERR-ALREADY-MINTED` | Segment ID has already been minted |
| u104 | `ERR-INVALID-SEGMENT-ID` | Segment ID is empty or invalid |
| u105 | `ERR-QA-ALREADY-RECORDED` | A QA record already exists for this token |
| u106 | `ERR-INVALID-PARAMS` | One or more parameters failed validation |
| u107 | `ERR-TRANSFER-NOT-ALLOWED` | Token is locked and cannot be transferred |
| u108 | `ERR-NOT-TOKEN-OWNER` | Caller does not own the token |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) 18+ (optional, for off-chain tooling)
- [Stacks CLI](https://docs.hiro.so/stacks-cli) (optional, for manual deployment)

### Setup

1. Clone the repository:

   ```bash
   git clone https://github.com/your-org/fibersig.git
   cd fibersig
   ```

2. Install Clarinet if you have not already:

   ```bash
   brew install clarinet
   ```

   Or via the installer script:

   ```bash
   curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
   sudo mv clarinet /usr/local/bin
   ```

3. Verify the setup:

   ```bash
   clarinet check
   ```

---

## Testing

Run the full test suite with Clarinet:

```bash
clarinet test
```

Launch an interactive console to call functions manually:

```bash
clarinet console
```

Example console session:

```clarity
;; Mint a segment
(contract-call? .fibersig mint-segment "SEG-2024-001" "BATCH-42" u10050 u12 u1310 tx-sender)

;; Record QA telemetry
(contract-call? .fibersig record-qa u1 u350 u5000 u2700 u250000 true "G.652.D" "Passed all visual and optical tests.")

;; Fetch the full record
(contract-call? .fibersig get-full-record u1)

;; Look up a token by physical segment ID
(contract-call? .fibersig get-token-by-segment-id "SEG-2024-001")
```

---

## Deployment

### Testnet

1. Configure your deployer account. Add your mnemonic to `~/.stacks/keychain.json` or set it as an environment variable per your toolchain.

2. Deploy using Clarinet:

   ```bash
   clarinet deployments apply --devnet
   ```

   Or target testnet directly:

   ```bash
   clarinet deployments generate --testnet
   clarinet deployments apply --testnet
   ```

3. Verify the deployment by querying the contract on the [Hiro Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet

1. Ensure the deployer wallet holds sufficient STX to cover transaction fees.

2. Generate and review the mainnet deployment plan:

   ```bash
   clarinet deployments generate --mainnet
   ```

3. Apply the deployment:

   ```bash
   clarinet deployments apply --mainnet
   ```

4. After deployment, update the base URI to your production metadata endpoint:

   ```clarity
   (contract-call? .fibersig set-base-uri "https://fibersig.io/meta/")
   ```

5. Optionally approve operator principals for your manufacturing or QA systems:

   ```clarity
   (contract-call? .fibersig set-operator 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ true)
   ```

---

## Data Encoding Reference

| Field | Unit | Scale Factor | Example Raw Value | Decoded Value |
|-------|------|-------------|-------------------|---------------|
| `length-m` | meters | x100 | `10050` | 100.50 m |
| `attenuation-db-km` | dB/km | x1000 | `350` | 0.350 dB/km |
| `bandwidth-mhz-km` | MHz·km | x10 | `5000` | 500.0 MHz·km |
| `jacket-od-um` | micrometers | x1 | `250000` | 250,000 µm (250 mm) |

---

## License

MIT