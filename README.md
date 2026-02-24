# ArtCert

On-chain NFT certificates of authenticity and provenance for physical artwork. ArtCert anchors creative ownership on the Stacks blockchain by issuing SIP-009-compliant NFTs that carry rich metadata, a cryptographic artwork hash, full provenance history, and appraiser-backed valuations.

---

## Features

- **SIP-009 NFT certificates** — each physical artwork receives a unique, transferable on-chain certificate
- **Cryptographic binding** — SHA-256 hash of the high-resolution artwork image stored on-chain for tamper-evident verification
- **Provenance history** — append-only log of ownership transfers, exhibitions, loans, and restorations
- **Appraiser registry** — contract owner registers trusted appraisers who can issue certificates and record valuations
- **Appraisal records** — appraisers attach USD valuations and notes directly to certificates
- **Revocation** — issuers and the contract owner can revoke certificates with a recorded reason
- **Transfer control** — certificate owners can lock or unlock transferability at any time
- **Metadata URI updates** — issuers can point certificates to updated IPFS or Arweave metadata
- **On-chain authentication** — read-only calls return authenticity fields and hash verification results without a transaction

---

## Contract Functions

### Appraiser Management

#### `register-appraiser`
| Parameter | Type | Description |
|-----------|------|-------------|
| `appraiser` | `principal` | Address to register as an appraiser |
| `name` | `string-ascii 64` | Human-readable name of the appraiser |

Registers a new trusted appraiser. Callable by the contract owner only. Reverts if the address is already registered.

---

#### `deactivate-appraiser`
| Parameter | Type | Description |
|-----------|------|-------------|
| `appraiser` | `principal` | Address of the appraiser to deactivate |

Marks an appraiser as inactive, revoking their ability to issue certificates or add appraisals. Callable by the contract owner only.

---

#### `get-appraiser` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `appraiser` | `principal` | Address to look up |

Returns the appraiser record `{ name, registered-at, active }`, or `none` if not found.

---

### Certificate Issuance

#### `issue-certificate`
| Parameter | Type | Description |
|-----------|------|-------------|
| `artist` | `string-ascii 64` | Name of the artist |
| `title` | `string-ascii 128` | Title of the artwork |
| `medium` | `string-ascii 64` | Medium (e.g. "oil on canvas") |
| `dimensions` | `string-ascii 64` | Physical dimensions |
| `year-created` | `uint` | Year the artwork was created |
| `edition` | `string-ascii 32` | Edition descriptor (e.g. "1/1", "3/10") |
| `artwork-hash` | `buff 32` | SHA-256 hash of the high-resolution artwork image |
| `metadata-uri` | `string-ascii 256` | IPFS or Arweave URI for extended metadata |
| `recipient` | `principal` | Address that will receive the certificate NFT |

Mints a new `art-cert` NFT to the recipient, stores all certificate metadata, and records an initial ownership provenance entry. Callable by the contract owner or any active registered appraiser. Returns the new `cert-id`.

---

### SIP-009 Interface

#### `transfer`
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to transfer |
| `sender` | `principal` | Current owner |
| `recipient` | `principal` | New owner |

Transfers the NFT, updates the stored owner, and appends an ownership provenance entry. Fails if the certificate is revoked or transferability is locked.

---

#### `get-last-token-id` _(read-only)_
Returns `(ok uint)` — the highest certificate ID issued to date.

---

#### `get-token-uri` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |

Returns `(ok (optional string-ascii 256))` — the metadata URI for the token.

---

#### `get-owner` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |

Returns `(ok (optional principal))` — the current NFT owner according to the ledger.

---

### Certificate Management

#### `revoke-certificate`
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to revoke |
| `reason` | `string-ascii 256` | Reason for revocation |

Marks the certificate as revoked and records the reason in the provenance log. Callable by the original issuer or the contract owner. A revoked certificate cannot be transferred, appraised, or revoked again.

---

#### `set-transferable`
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to update |
| `transferable` | `bool` | `true` to allow transfers, `false` to lock |

Enables or disables transfers for the certificate. Callable by the current certificate owner only. Cannot be called on a revoked certificate.

---

#### `update-metadata-uri`
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to update |
| `new-uri` | `string-ascii 256` | New IPFS or Arweave URI |

Updates the stored metadata URI and the SIP-009 token URI mapping. Callable by the original issuer or the contract owner.

---

### Provenance

#### `add-provenance-entry`
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to annotate |
| `entry-type` | `string-ascii 16` | One of: `"ownership"`, `"exhibition"`, `"loan"`, `"restoration"` |
| `from-party` | `string-ascii 64` | Originating party |
| `to-party` | `string-ascii 64` | Receiving party |
| `location` | `string-ascii 128` | Physical or institutional location |
| `notes` | `string-ascii 256` | Free-text notes |

Appends a provenance entry to the certificate's immutable history. Callable by the certificate owner, the original issuer, any active appraiser, or the contract owner.

---

#### `get-provenance-entry` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `provenance-id` | `uint` | Global provenance entry ID |

Returns the full provenance record or `none`.

---

#### `get-provenance-by-seq` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |
| `seq` | `uint` | Zero-based index within the certificate's provenance list |

Returns the provenance entry at position `seq` for the given certificate, or `none`.

---

#### `get-provenance-count` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |

Returns the total number of provenance entries recorded for the certificate.

---

### Appraisals

#### `add-appraisal`
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to appraise |
| `valuation-usd` | `uint` | Valuation in USD cents (e.g. `150000` = $1,500.00) |
| `notes` | `string-ascii 256` | Appraiser notes |

Records an appraisal against the certificate. Callable by active registered appraisers only. Returns the new `appraisal-id`.

---

#### `get-appraisal` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |
| `appraisal-id` | `uint` | Appraisal record index |

Returns the appraisal record or `none`.

---

#### `get-appraisal-count` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |

Returns the total number of appraisals recorded for the certificate.

---

### Verification and Queries

#### `get-certificate` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |

Returns the full certificate record or `none`.

---

#### `get-certificate-status` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to query |

Returns a concise status tuple: `{ cert-id, owner, revoked, transferable, issued-at, issued-by }`.

---

#### `authenticate-certificate` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to authenticate |

Returns key authenticity fields including `artist`, `title`, `edition`, `artwork-hash`, `issued-by`, `issued-at`, `revoked`, and `valid`. Use this for quick on-chain or off-chain authenticity checks.

---

#### `verify-artwork-hash` _(read-only)_
| Parameter | Type | Description |
|-----------|------|-------------|
| `cert-id` | `uint` | Certificate to check against |
| `claimed-hash` | `buff 32` | SHA-256 hash to verify |

Returns `{ cert-id, matches, revoked }`. Compute the SHA-256 of the artwork image off-chain and pass it here to confirm it matches the hash committed at issuance.

---

#### `get-total-certificates` _(read-only)_
Returns the total number of certificates ever issued.

---

## Error Codes

| Code | Constant | Meaning |
|------|----------|---------|
| `u100` | `ERR-NOT-OWNER` | Caller is not the contract owner |
| `u101` | `ERR-NOT-AUTHORIZED` | Caller lacks permission for this action |
| `u102` | `ERR-CERT-NOT-FOUND` | No certificate exists with the given ID |
| `u103` | `ERR-ALREADY-EXISTS` | Resource already exists |
| `u104` | `ERR-INVALID-PARAM` | A required parameter is empty or invalid |
| `u105` | `ERR-TRANSFER-BLOCKED` | Certificate transferability is locked |
| `u106` | `ERR-PROVENANCE-NOT-FOUND` | Provenance entry does not exist |
| `u107` | `ERR-CERT-REVOKED` | Certificate has been revoked |
| `u108` | `ERR-APPRAISER-NOT-FOUND` | Appraiser address is not registered |
| `u109` | `ERR-NOT-APPRAISER` | Caller is not a registered active appraiser |
| `u110` | `ERR-ALREADY-REGISTERED` | Appraiser address is already registered |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) 18+ (optional, for off-chain tooling)

### Setup

Clone the repository and install Clarinet if you have not already:

```sh
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh   # required for Clarinet build
brew install clarinet        # macOS via Homebrew
# or
winget install HiroSystems.Clarinet  # Windows
```

Create a new Clarinet project and add the contract:

```sh
clarinet new artcert
cd artcert
```

Place `artcert.clar` in the `contracts/` directory, then register it in `Clarinet.toml`:

```toml
[contracts.artcert]
path = "contracts/artcert.clar"
```

### Check and Test

```sh
clarinet check          # type-check and syntax validation
clarinet test           # run the test suite in tests/
clarinet console        # open an interactive REPL against the contract
```

---

## Deployment

### Testnet

1. Fund a Stacks testnet address via the [Stacks faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).
2. Add the deployer account to `settings/Testnet.toml`:

```toml
[accounts.deployer]
mnemonic = "your twenty four word mnemonic phrase here ..."
```

3. Deploy with Clarinet:

```sh
clarinet deployments generate --testnet
clarinet deployments apply --testnet
```

### Mainnet

1. Ensure the deployer wallet holds sufficient STX for the deployment fee.
2. Generate and review the mainnet deployment plan:

```sh
clarinet deployments generate --mainnet
```

3. Inspect `deployments/default.mainnet-plan.yaml`, then apply:

```sh
clarinet deployments apply --mainnet
```

The contract address will be `<deployer-address>.artcert`. Record this address — it is required for all subsequent contract calls and for constructing the `CONTRACT-OWNER` principal that controls appraiser registration and certificate revocation.

---

## Usage Examples

The following examples use the Clarinet console (`clarinet console`) against a local devnet.

**Register an appraiser**
```clarity
(contract-call? .artcert register-appraiser 'ST2... "Christie's Authentication")
```

**Issue a certificate**
```clarity
(contract-call? .artcert issue-certificate
  "Frida Kahlo"
  "Self-Portrait with Thorn Necklace"
  "oil on canvas"
  "47 x 38.5 cm"
  u1940
  "1/1"
  0x<sha256-hash-hex>
  "ipfs://Qm..."
  'ST3RECIPIENT...
)
```

**Add a provenance entry**
```clarity
(contract-call? .artcert add-provenance-entry
  u1
  "exhibition"
  "Private Collection"
  "Museum of Modern Art"
  "New York, NY"
  "Exhibited in MoMA Retrospective 2025"
)
```

**Verify an artwork hash**
```clarity
(contract-call? .artcert verify-artwork-hash u1 0x<sha256-hash-hex>)
```

**Authenticate a certificate**
```clarity
(contract-call? .artcert authenticate-certificate u1)
```

---

## License

MIT