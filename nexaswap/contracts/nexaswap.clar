;; Automated Market Maker (AMM) Contract
;; A simple AMM for token swapping with liquidity pools

;; Error constants
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u1200))
(define-constant ERR-SLIPPAGE-EXCEEDED (err u1201))
(define-constant ERR-INVALID-AMOUNT (err u1202))
(define-constant ERR-POOL-NOT-FOUND (err u1203))
(define-constant ERR-INSUFFICIENT-BALANCE (err u1204))
(define-constant ERR-ZERO-LIQUIDITY (err u1205))
(define-constant ERR-MINIMUM-LIQUIDITY (err u1206))

;; Constants
(define-constant MINIMUM-LIQUIDITY u1000)
(define-constant FEE-RATE u30) ;; 0.3% fee

;; Data variables
(define-data-var exchange-counter uint u0)
(define-data-var accumulated-fees uint u0)

;; SIP-010 token trait
(define-trait sip-010-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 32) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
  )
)

;; Data maps
(define-map exchange-pools
  { exchange-id: uint }
  {
    asset-a: principal,
    asset-b: principal,
    balance-a: uint,
    balance-b: uint,
    share-supply: uint,
    initialization-block: uint
  }
)

(define-map provider-stakes
  { exchange-id: uint, liquidity-provider: principal }
  { stake-shares: uint, latest-action: uint }
)

(define-map asset-combinations
  { asset-a: principal, asset-b: principal }
  { exchange-id: uint }
)

;; Create a new liquidity pool
(define-public (create-pool
  (asset-a <sip-010-trait>)
  (asset-b <sip-010-trait>)
  (deposit-a uint)
  (deposit-b uint)
)
  (let
    (
      (exchange-id (+ (var-get exchange-counter) u1))
      (asset-a-contract (contract-of asset-a))
      (asset-b-contract (contract-of asset-b))
      (minted-shares (pow (+ (* deposit-a deposit-b) u1) u1))
    )
    (asserts! (> deposit-a u0) ERR-INVALID-AMOUNT)
    (asserts! (> deposit-b u0) ERR-INVALID-AMOUNT)
    (asserts! (not (is-eq asset-a-contract asset-b-contract)) ERR-INVALID-AMOUNT)
    (asserts! (is-none (map-get? asset-combinations { asset-a: asset-a-contract, asset-b: asset-b-contract })) ERR-POOL-NOT-FOUND)
    (asserts! (is-none (map-get? asset-combinations { asset-a: asset-b-contract, asset-b: asset-a-contract })) ERR-POOL-NOT-FOUND)
    
    ;; Transfer tokens from user to contract
    (try! (contract-call? asset-a transfer deposit-a tx-sender (as-contract tx-sender) none))
    (try! (contract-call? asset-b transfer deposit-b tx-sender (as-contract tx-sender) none))
    
    ;; Create pool
    (map-set exchange-pools
      { exchange-id: exchange-id }
      {
        asset-a: asset-a-contract,
        asset-b: asset-b-contract,
        balance-a: deposit-a,
        balance-b: deposit-b,
        share-supply: minted-shares,
        initialization-block: block-height
      }
    )
    
    ;; Set token pair mappings
    (map-set asset-combinations
      { asset-a: asset-a-contract, asset-b: asset-b-contract }
      { exchange-id: exchange-id }
    )
    
    ;; Give initial liquidity shares to creator
    (map-set provider-stakes
      { exchange-id: exchange-id, liquidity-provider: tx-sender }
      { stake-shares: minted-shares, latest-action: block-height }
    )
    
    (var-set exchange-counter exchange-id)
    (ok exchange-id)
  )
)

;; Add liquidity to existing pool
(define-public (add-liquidity
  (exchange-id uint)
  (asset-a <sip-010-trait>)
  (asset-b <sip-010-trait>)
  (deposit-a uint)
  (deposit-b uint)
  (minimum-shares uint)
)
  (let
    (
      (exchange-info (unwrap! (map-get? exchange-pools { exchange-id: exchange-id }) ERR-POOL-NOT-FOUND))
      (balance-a (get balance-a exchange-info))
      (balance-b (get balance-b exchange-info))
      (share-supply (get share-supply exchange-info))
      (calculated-b (/ (* deposit-a balance-b) balance-a))
      (calculated-a (/ (* deposit-b balance-a) balance-b))
      (final-a (if (<= calculated-a deposit-a) calculated-a deposit-a))
      (final-b (if (<= calculated-b deposit-b) calculated-b deposit-b))
      (new-shares (/ (* final-a share-supply) balance-a))
      (existing-stake (default-to { stake-shares: u0, latest-action: u0 } 
        (map-get? provider-stakes { exchange-id: exchange-id, liquidity-provider: tx-sender })))
    )
    (asserts! (>= new-shares minimum-shares) ERR-SLIPPAGE-EXCEEDED)
    (asserts! (> new-shares u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer tokens
    (try! (contract-call? asset-a transfer final-a tx-sender (as-contract tx-sender) none))
    (try! (contract-call? asset-b transfer final-b tx-sender (as-contract tx-sender) none))
    
    ;; Update pool reserves and shares
    (map-set exchange-pools
      { exchange-id: exchange-id }
      (merge exchange-info {
        balance-a: (+ balance-a final-a),
        balance-b: (+ balance-b final-b),
        share-supply: (+ share-supply new-shares)
      })
    )
    
    ;; Update user position
    (map-set provider-stakes
      { exchange-id: exchange-id, liquidity-provider: tx-sender }
      {
        stake-shares: (+ (get stake-shares existing-stake) new-shares),
        latest-action: block-height
      }
    )
    
    (ok { shares-minted: new-shares, amount-a: final-a, amount-b: final-b })
  )
)

;; Remove liquidity from pool
(define-public (remove-liquidity
  (exchange-id uint)
  (asset-a <sip-010-trait>)
  (asset-b <sip-010-trait>)
  (withdrawn-shares uint)
  (minimum-a uint)
  (minimum-b uint)
)
  (let
    (
      (exchange-info (unwrap! (map-get? exchange-pools { exchange-id: exchange-id }) ERR-POOL-NOT-FOUND))
      (provider-info (unwrap! (map-get? provider-stakes { exchange-id: exchange-id, liquidity-provider: tx-sender }) ERR-INSUFFICIENT-LIQUIDITY))
      (balance-a (get balance-a exchange-info))
      (balance-b (get balance-b exchange-info))
      (share-supply (get share-supply exchange-info))
      (returned-a (/ (* withdrawn-shares balance-a) share-supply))
      (returned-b (/ (* withdrawn-shares balance-b) share-supply))
    )
    (asserts! (>= (get stake-shares provider-info) withdrawn-shares) ERR-INSUFFICIENT-LIQUIDITY)
    (asserts! (>= returned-a minimum-a) ERR-SLIPPAGE-EXCEEDED)
    (asserts! (>= returned-b minimum-b) ERR-SLIPPAGE-EXCEEDED)
    (asserts! (> withdrawn-shares u0) ERR-INVALID-AMOUNT)
    
    ;; Transfer tokens back to user
    (try! (as-contract (contract-call? asset-a transfer returned-a tx-sender tx-sender none)))
    (try! (as-contract (contract-call? asset-b transfer returned-b tx-sender tx-sender none)))
    
    ;; Update pool reserves and shares
    (map-set exchange-pools
      { exchange-id: exchange-id }
      (merge exchange-info {
        balance-a: (- balance-a returned-a),
        balance-b: (- balance-b returned-b),
        share-supply: (- share-supply withdrawn-shares)
      })
    )
    
    ;; Update user position
    (let ((shares-left (- (get stake-shares provider-info) withdrawn-shares)))
      (if (> shares-left u0)
        (map-set provider-stakes
          { exchange-id: exchange-id, liquidity-provider: tx-sender }
          { stake-shares: shares-left, latest-action: block-height }
        )
        (map-delete provider-stakes { exchange-id: exchange-id, liquidity-provider: tx-sender })
      )
    )
    
    (ok { amount-a: returned-a, amount-b: returned-b })
  )
)

;; Swap tokens
(define-public (swap-tokens
  (exchange-id uint)
  (input-asset <sip-010-trait>)
  (output-asset <sip-010-trait>)
  (input-quantity uint)
  (minimum-output uint)
)
  (let
    (
      (exchange-info (unwrap! (map-get? exchange-pools { exchange-id: exchange-id }) ERR-POOL-NOT-FOUND))
      (input-contract (contract-of input-asset))
      (output-contract (contract-of output-asset))
      (swap-direction (is-eq input-contract (get asset-a exchange-info)))
      (input-reserve (if swap-direction (get balance-a exchange-info) (get balance-b exchange-info)))
      (output-reserve (if swap-direction (get balance-b exchange-info) (get balance-a exchange-info)))
      (net-input (- input-quantity (/ (* input-quantity FEE-RATE) u10000)))
      (output-quantity (/ (* net-input output-reserve) (+ input-reserve net-input)))
    )
    (asserts! (> input-quantity u0) ERR-INVALID-AMOUNT)
    (asserts! (>= output-quantity minimum-output) ERR-SLIPPAGE-EXCEEDED)
    (asserts! (< output-quantity output-reserve) ERR-INSUFFICIENT-LIQUIDITY)
    (asserts! 
      (or 
        (and (is-eq input-contract (get asset-a exchange-info)) (is-eq output-contract (get asset-b exchange-info)))
        (and (is-eq input-contract (get asset-b exchange-info)) (is-eq output-contract (get asset-a exchange-info)))
      ) 
      ERR-POOL-NOT-FOUND
    )
    
    ;; Transfer input token from user to contract
    (try! (contract-call? input-asset transfer input-quantity tx-sender (as-contract tx-sender) none))
    
    ;; Transfer output token from contract to user
    (try! (as-contract (contract-call? output-asset transfer output-quantity tx-sender tx-sender none)))
    
    ;; Update pool reserves
    (map-set exchange-pools
      { exchange-id: exchange-id }
      (merge exchange-info 
        (if swap-direction
          { balance-a: (+ input-reserve input-quantity), balance-b: (- output-reserve output-quantity) }
          { balance-a: (- output-reserve output-quantity), balance-b: (+ input-reserve input-quantity) }
        )
      )
    )
    
    ;; Update fee collection
    (var-set accumulated-fees (+ (var-get accumulated-fees) (- input-quantity net-input)))
    
    (ok output-quantity)
  )
)

;; Calculate swap output amount
(define-read-only (get-amount-out (exchange-id uint) (input-quantity uint) (input-asset principal))
  (match (map-get? exchange-pools { exchange-id: exchange-id })
    exchange-info
      (let
        (
          (swap-direction (is-eq input-asset (get asset-a exchange-info)))
          (input-reserve (if swap-direction (get balance-a exchange-info) (get balance-b exchange-info)))
          (output-reserve (if swap-direction (get balance-b exchange-info) (get balance-a exchange-info)))
          (net-input (- input-quantity (/ (* input-quantity FEE-RATE) u10000)))
        )
        (if (> input-quantity u0)
          (some (/ (* net-input output-reserve) (+ input-reserve net-input)))
          none
        )
      )
    none
  )
)

;; Read-only functions
(define-read-only (get-pool (exchange-id uint))
  (map-get? exchange-pools { exchange-id: exchange-id })
)

(define-read-only (get-liquidity-position (exchange-id uint) (liquidity-provider principal))
  (map-get? provider-stakes { exchange-id: exchange-id, liquidity-provider: liquidity-provider })
)

(define-read-only (get-pool-by-tokens (asset-a principal) (asset-b principal))
  (match (map-get? asset-combinations { asset-a: asset-a, asset-b: asset-b })
    combination-data (map-get? exchange-pools { exchange-id: (get exchange-id combination-data) })
    (match (map-get? asset-combinations { asset-a: asset-b, asset-b: asset-a })
      combination-data (map-get? exchange-pools { exchange-id: (get exchange-id combination-data) })
      none
    )
  )
)

(define-read-only (get-pool-count)
  (var-get exchange-counter)
)

(define-read-only (get-total-fees-collected)
  (var-get accumulated-fees)
)

(define-read-only (calculate-share-value (exchange-id uint) (stake-shares uint))
  (match (map-get? exchange-pools { exchange-id: exchange-id })
    exchange-info
      (let
        (
          (share-supply (get share-supply exchange-info))
        )
        (if (> share-supply u0)
          {
            amount-a: (/ (* stake-shares (get balance-a exchange-info)) share-supply),
            amount-b: (/ (* stake-shares (get balance-b exchange-info)) share-supply)
          }
          { amount-a: u0, amount-b: u0 }
        )
      )
    { amount-a: u0, amount-b: u0 }
  )
)
