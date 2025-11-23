;; title: WbtcFarm
;; version: 1.0.0
;; summary: A high-liquidity AMM pool for trading tokenized Wrapped BTC on Stacks
;; description: AMM DEX pool optimizing yield generation for WBTC/STX trading pairs

;; traits
;;

;; token definitions
;; LP token for liquidity providers
(define-fungible-token wbtc-farm-lp)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-balance (err u101))
(define-constant err-insufficient-liquidity (err u102))
(define-constant err-slippage-exceeded (err u103))
(define-constant err-zero-amount (err u104))
(define-constant err-pool-empty (err u105))
(define-constant err-invalid-token (err u106))
(define-constant err-same-token (err u107))
(define-constant err-paused (err u108))
(define-constant err-already-initialized (err u109))
(define-constant err-not-initialized (err u110))

;; Fee constants (in basis points, 1 bp = 0.01%)
(define-constant swap-fee-bp u30) ;; 0.3% swap fee
(define-constant protocol-fee-bp u5) ;; 0.05% protocol fee
(define-constant fee-denominator u10000)

;; Precision for calculations
(define-constant precision u1000000)

;; data vars
(define-data-var pool-initialized bool false)
(define-data-var is-paused bool false)
(define-data-var total-stx-balance uint u0)
(define-data-var total-wbtc-balance uint u0)
(define-data-var protocol-fees-stx uint u0)
(define-data-var protocol-fees-wbtc uint u0)
(define-data-var cumulative-yield uint u0)
(define-data-var last-block-update uint u0)

;; data maps
;; Track individual LP positions and their entry points for yield calculation
(define-map lp-positions
  principal
  {
    lp-tokens: uint,
    entry-yield-index: uint,
    stx-deposited: uint,
    wbtc-deposited: uint
  }
)

;; Track pending rewards per LP
(define-map pending-rewards
  principal
  {
    stx-rewards: uint,
    wbtc-rewards: uint
  }
)

;; public functions

;; Initialize the pool with initial liquidity
(define-public (initialize-pool (stx-amount uint) (wbtc-amount uint))
  (begin
    (asserts! (not (var-get pool-initialized)) err-already-initialized)
    (asserts! (> stx-amount u0) err-zero-amount)
    (asserts! (> wbtc-amount u0) err-zero-amount)

    ;; Transfer initial liquidity from sender
    (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

    ;; Calculate initial LP tokens (geometric mean)
    (let (
      (initial-lp-tokens (sqrt-uint (* stx-amount wbtc-amount)))
    )
      ;; Mint LP tokens to provider
      (try! (ft-mint? wbtc-farm-lp initial-lp-tokens tx-sender))

      ;; Update pool state
      (var-set total-stx-balance stx-amount)
      (var-set total-wbtc-balance wbtc-amount)
      (var-set pool-initialized true)
      (var-set last-block-update stacks-block-height)

      ;; Record LP position
      (map-set lp-positions tx-sender {
        lp-tokens: initial-lp-tokens,
        entry-yield-index: u0,
        stx-deposited: stx-amount,
        wbtc-deposited: wbtc-amount
      })

      (ok initial-lp-tokens)
    )
  )
)

;; Add liquidity to the pool
(define-public (add-liquidity (stx-amount uint) (min-lp-tokens uint))
  (begin
    (asserts! (var-get pool-initialized) err-not-initialized)
    (asserts! (not (var-get is-paused)) err-paused)
    (asserts! (> stx-amount u0) err-zero-amount)

    (let (
      (stx-reserve (var-get total-stx-balance))
      (wbtc-reserve (var-get total-wbtc-balance))
      (lp-supply (ft-get-supply wbtc-farm-lp))
      ;; Calculate required WBTC amount to maintain ratio
      (wbtc-amount (/ (* stx-amount wbtc-reserve) stx-reserve))
      ;; Calculate LP tokens to mint
      (lp-tokens-to-mint (/ (* stx-amount lp-supply) stx-reserve))
    )
      (asserts! (>= lp-tokens-to-mint min-lp-tokens) err-slippage-exceeded)

      ;; Transfer tokens from sender
      (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

      ;; Mint LP tokens
      (try! (ft-mint? wbtc-farm-lp lp-tokens-to-mint tx-sender))

      ;; Update reserves
      (var-set total-stx-balance (+ stx-reserve stx-amount))
      (var-set total-wbtc-balance (+ wbtc-reserve wbtc-amount))

      ;; Update LP position
      (match (map-get? lp-positions tx-sender)
        existing-position
          (map-set lp-positions tx-sender {
            lp-tokens: (+ (get lp-tokens existing-position) lp-tokens-to-mint),
            entry-yield-index: (var-get cumulative-yield),
            stx-deposited: (+ (get stx-deposited existing-position) stx-amount),
            wbtc-deposited: (+ (get wbtc-deposited existing-position) wbtc-amount)
          })
        (map-set lp-positions tx-sender {
          lp-tokens: lp-tokens-to-mint,
          entry-yield-index: (var-get cumulative-yield),
          stx-deposited: stx-amount,
          wbtc-deposited: wbtc-amount
        })
      )

      (ok { lp-tokens: lp-tokens-to-mint, wbtc-required: wbtc-amount })
    )
  )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (lp-amount uint) (min-stx uint) (min-wbtc uint))
  (begin
    (asserts! (var-get pool-initialized) err-not-initialized)
    (asserts! (> lp-amount u0) err-zero-amount)

    (let (
      (stx-reserve (var-get total-stx-balance))
      (wbtc-reserve (var-get total-wbtc-balance))
      (lp-supply (ft-get-supply wbtc-farm-lp))
      ;; Calculate tokens to return
      (stx-to-return (/ (* lp-amount stx-reserve) lp-supply))
      (wbtc-to-return (/ (* lp-amount wbtc-reserve) lp-supply))
    )
      (asserts! (>= stx-to-return min-stx) err-slippage-exceeded)
      (asserts! (>= wbtc-to-return min-wbtc) err-slippage-exceeded)
      (asserts! (<= lp-amount (ft-get-balance wbtc-farm-lp tx-sender)) err-insufficient-balance)

      ;; Burn LP tokens
      (try! (ft-burn? wbtc-farm-lp lp-amount tx-sender))

      ;; Transfer tokens back to user
      (try! (as-contract (stx-transfer? stx-to-return tx-sender tx-sender)))

      ;; Update reserves
      (var-set total-stx-balance (- stx-reserve stx-to-return))
      (var-set total-wbtc-balance (- wbtc-reserve wbtc-to-return))

      ;; Update LP position
      (match (map-get? lp-positions tx-sender)
        existing-position
          (if (<= (get lp-tokens existing-position) lp-amount)
            (map-delete lp-positions tx-sender)
            (map-set lp-positions tx-sender {
              lp-tokens: (- (get lp-tokens existing-position) lp-amount),
              entry-yield-index: (get entry-yield-index existing-position),
              stx-deposited: (- (get stx-deposited existing-position) stx-to-return),
              wbtc-deposited: (- (get wbtc-deposited existing-position) wbtc-to-return)
            })
          )
        false
      )

      (ok { stx-returned: stx-to-return, wbtc-returned: wbtc-to-return })
    )
  )
)

;; Swap STX for WBTC
(define-public (swap-stx-for-wbtc (stx-amount uint) (min-wbtc-out uint))
  (begin
    (asserts! (var-get pool-initialized) err-not-initialized)
    (asserts! (not (var-get is-paused)) err-paused)
    (asserts! (> stx-amount u0) err-zero-amount)

    (let (
      (stx-reserve (var-get total-stx-balance))
      (wbtc-reserve (var-get total-wbtc-balance))
      ;; Calculate fee
      (fee-amount (/ (* stx-amount swap-fee-bp) fee-denominator))
      (protocol-fee (/ (* stx-amount protocol-fee-bp) fee-denominator))
      (stx-amount-after-fee (- stx-amount fee-amount))
      ;; Calculate output using constant product formula (x * y = k)
      (wbtc-out (get-amount-out stx-amount-after-fee stx-reserve wbtc-reserve))
    )
      (asserts! (>= wbtc-out min-wbtc-out) err-slippage-exceeded)
      (asserts! (< wbtc-out wbtc-reserve) err-insufficient-liquidity)

      ;; Transfer STX from user
      (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

      ;; Update reserves and fees
      (var-set total-stx-balance (+ stx-reserve stx-amount))
      (var-set total-wbtc-balance (- wbtc-reserve wbtc-out))
      (var-set protocol-fees-stx (+ (var-get protocol-fees-stx) protocol-fee))

      ;; Update cumulative yield for LPs
      (update-yield-index fee-amount u0)

      (ok { wbtc-out: wbtc-out, fee-paid: fee-amount })
    )
  )
)

;; Swap WBTC for STX
(define-public (swap-wbtc-for-stx (wbtc-amount uint) (min-stx-out uint))
  (begin
    (asserts! (var-get pool-initialized) err-not-initialized)
    (asserts! (not (var-get is-paused)) err-paused)
    (asserts! (> wbtc-amount u0) err-zero-amount)

    (let (
      (stx-reserve (var-get total-stx-balance))
      (wbtc-reserve (var-get total-wbtc-balance))
      ;; Calculate fee
      (fee-amount (/ (* wbtc-amount swap-fee-bp) fee-denominator))
      (protocol-fee (/ (* wbtc-amount protocol-fee-bp) fee-denominator))
      (wbtc-amount-after-fee (- wbtc-amount fee-amount))
      ;; Calculate output using constant product formula
      (stx-out (get-amount-out wbtc-amount-after-fee wbtc-reserve stx-reserve))
    )
      (asserts! (>= stx-out min-stx-out) err-slippage-exceeded)
      (asserts! (< stx-out stx-reserve) err-insufficient-liquidity)

      ;; Transfer STX to user
      (try! (as-contract (stx-transfer? stx-out tx-sender tx-sender)))

      ;; Update reserves and fees
      (var-set total-stx-balance (- stx-reserve stx-out))
      (var-set total-wbtc-balance (+ wbtc-reserve wbtc-amount))
      (var-set protocol-fees-wbtc (+ (var-get protocol-fees-wbtc) protocol-fee))

      ;; Update cumulative yield for LPs
      (update-yield-index u0 fee-amount)

      (ok { stx-out: stx-out, fee-paid: fee-amount })
    )
  )
)

;; Claim accumulated yield rewards
(define-public (claim-rewards)
  (let (
    (rewards (default-to { stx-rewards: u0, wbtc-rewards: u0 } (map-get? pending-rewards tx-sender)))
    (stx-rewards (get stx-rewards rewards))
    (wbtc-rewards (get wbtc-rewards rewards))
  )
    (asserts! (or (> stx-rewards u0) (> wbtc-rewards u0)) err-zero-amount)

    ;; Transfer rewards
    (if (> stx-rewards u0)
      (try! (as-contract (stx-transfer? stx-rewards tx-sender tx-sender)))
      true
    )

    ;; Reset pending rewards
    (map-set pending-rewards tx-sender { stx-rewards: u0, wbtc-rewards: u0 })

    (ok { stx-claimed: stx-rewards, wbtc-claimed: wbtc-rewards })
  )
)

;; Admin function: Pause/unpause the pool
(define-public (set-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set is-paused paused)
    (ok paused)
  )
)

;; Admin function: Withdraw protocol fees
(define-public (withdraw-protocol-fees)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)

    (let (
      (stx-fees (var-get protocol-fees-stx))
      (wbtc-fees (var-get protocol-fees-wbtc))
    )
      (if (> stx-fees u0)
        (begin
          (try! (as-contract (stx-transfer? stx-fees tx-sender contract-owner)))
          (var-set protocol-fees-stx u0)
        )
        true
      )

      (ok { stx-withdrawn: stx-fees, wbtc-withdrawn: wbtc-fees })
    )
  )
)

;; read only functions

;; Get current pool reserves
(define-read-only (get-pool-info)
  {
    stx-balance: (var-get total-stx-balance),
    wbtc-balance: (var-get total-wbtc-balance),
    lp-supply: (ft-get-supply wbtc-farm-lp),
    is-paused: (var-get is-paused),
    initialized: (var-get pool-initialized)
  }
)

;; Get LP position for a user
(define-read-only (get-lp-position (user principal))
  (map-get? lp-positions user)
)

;; Get pending rewards for a user
(define-read-only (get-pending-rewards (user principal))
  (default-to { stx-rewards: u0, wbtc-rewards: u0 } (map-get? pending-rewards user))
)

;; Calculate expected output for STX to WBTC swap
(define-read-only (get-stx-to-wbtc-quote (stx-amount uint))
  (let (
    (stx-reserve (var-get total-stx-balance))
    (wbtc-reserve (var-get total-wbtc-balance))
    (fee-amount (/ (* stx-amount swap-fee-bp) fee-denominator))
    (stx-amount-after-fee (- stx-amount fee-amount))
  )
    {
      wbtc-out: (get-amount-out stx-amount-after-fee stx-reserve wbtc-reserve),
      fee: fee-amount
    }
  )
)

;; Calculate expected output for WBTC to STX swap
(define-read-only (get-wbtc-to-stx-quote (wbtc-amount uint))
  (let (
    (stx-reserve (var-get total-stx-balance))
    (wbtc-reserve (var-get total-wbtc-balance))
    (fee-amount (/ (* wbtc-amount swap-fee-bp) fee-denominator))
    (wbtc-amount-after-fee (- wbtc-amount fee-amount))
  )
    {
      stx-out: (get-amount-out wbtc-amount-after-fee wbtc-reserve stx-reserve),
      fee: fee-amount
    }
  )
)

;; Get current exchange rate
(define-read-only (get-exchange-rate)
  (let (
    (stx-reserve (var-get total-stx-balance))
    (wbtc-reserve (var-get total-wbtc-balance))
  )
    (if (> wbtc-reserve u0)
      (ok (/ (* stx-reserve precision) wbtc-reserve))
      err-pool-empty
    )
  )
)

;; Get protocol fees accumulated
(define-read-only (get-protocol-fees)
  {
    stx-fees: (var-get protocol-fees-stx),
    wbtc-fees: (var-get protocol-fees-wbtc)
  }
)

;; Calculate LP tokens for given deposit
(define-read-only (calculate-lp-tokens (stx-amount uint))
  (let (
    (stx-reserve (var-get total-stx-balance))
    (lp-supply (ft-get-supply wbtc-farm-lp))
  )
    (if (> stx-reserve u0)
      (/ (* stx-amount lp-supply) stx-reserve)
      u0
    )
  )
)

;; private functions

;; Calculate output amount using constant product formula
(define-private (get-amount-out (amount-in uint) (reserve-in uint) (reserve-out uint))
  (let (
    (numerator (* amount-in reserve-out))
    (denominator (+ reserve-in amount-in))
  )
    (/ numerator denominator)
  )
)

;; Update cumulative yield index when fees are collected
(define-private (update-yield-index (stx-fee uint) (wbtc-fee uint))
  (let (
    (lp-supply (ft-get-supply wbtc-farm-lp))
    (yield-increase (if (> lp-supply u0)
      (/ (* (+ stx-fee wbtc-fee) precision) lp-supply)
      u0
    ))
  )
    (var-set cumulative-yield (+ (var-get cumulative-yield) yield-increase))
    (var-set last-block-update stacks-block-height)
  )
)

;; Integer square root using Newton's method (for initial LP calculation)
;; Note: Using custom implementation as sqrt-uint for compatibility
(define-private (sqrt-uint (n uint))
  (if (<= n u1)
    n
    (let (
      (x0 (/ n u2))
      (x1 (/ (+ x0 (/ n x0)) u2))
      (x2 (/ (+ x1 (/ n x1)) u2))
      (x3 (/ (+ x2 (/ n x2)) u2))
      (x4 (/ (+ x3 (/ n x3)) u2))
    )
      x4
    )
  )
)
