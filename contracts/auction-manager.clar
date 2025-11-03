;; title: auction-manager
;; version: 1.0.0
;; summary: Trustless auction platform for digital and physical goods
;; description: Manages English and Dutch auctions with bid escrow and automated settlements

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-auction-not-found (err u101))
(define-constant err-auction-ended (err u102))
(define-constant err-auction-active (err u103))
(define-constant err-not-seller (err u104))
(define-constant err-bid-too-low (err u105))
(define-constant err-no-bids (err u106))
(define-constant err-already-finalized (err u107))
(define-constant err-cannot-cancel (err u108))
(define-constant err-invalid-auction-type (err u109))

;; Auction types
(define-constant auction-type-english u1)
(define-constant auction-type-dutch u2)

;; Auction statuses
(define-constant status-active u1)
(define-constant status-ended u2)
(define-constant status-finalized u3)
(define-constant status-cancelled u4)

(define-constant anti-snipe-extension u10) ;; 10 blocks
(define-constant min-bid-increment u100000) ;; 0.1 STX

;; data vars
(define-data-var next-auction-id uint u1)
(define-data-var total-auctions-created uint u0)
(define-data-var total-volume uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2%

;; data maps
;; Auctions
(define-map auctions
  { auction-id: uint }
  {
    seller: principal,
    item-title: (string-ascii 128),
    item-description: (string-ascii 512),
    auction-type: uint,
    starting-price: uint,
    reserve-price: uint,
    current-price: uint,
    start-block: uint,
    end-block: uint,
    highest-bidder: (optional principal),
    bid-count: uint,
    status: uint,
    finalized: bool
  }
)

;; Bids
(define-map bids
  { auction-id: uint, bidder: principal }
  {
    amount: uint,
    bid-time: uint,
    withdrawn: bool
  }
)

;; Bid history
(define-map bid-history
  { auction-id: uint, bid-index: uint }
  {
    bidder: principal,
    amount: uint,
    bid-time: uint
  }
)

;; Escrow balances
(define-map escrow-balances
  { auction-id: uint, bidder: principal }
  {
    amount: uint
  }
)

;; Seller auctions
(define-map seller-auctions
  { seller: principal, index: uint }
  {
    auction-id: uint
  }
)

;; Seller stats
(define-map seller-stats
  { seller: principal }
  {
    total-auctions: uint,
    successful-auctions: uint,
    total-earned: uint
  }
)

;; Bidder stats
(define-map bidder-stats
  { bidder: principal }
  {
    total-bids: uint,
    won-auctions: uint,
    total-spent: uint
  }
)

;; public functions

;; Create English auction
(define-public (create-english-auction
  (item-title (string-ascii 128))
  (item-description (string-ascii 512))
  (starting-price uint)
  (reserve-price uint)
  (duration uint)
)
  (let
    (
      (auction-id (var-get next-auction-id))
      (caller tx-sender)
      (seller-stat (default-to { total-auctions: u0, successful-auctions: u0, total-earned: u0 }
        (map-get? seller-stats { seller: caller })))
    )
    (map-set auctions
      { auction-id: auction-id }
      {
        seller: caller,
        item-title: item-title,
        item-description: item-description,
        auction-type: auction-type-english,
        starting-price: starting-price,
        reserve-price: reserve-price,
        current-price: starting-price,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height duration),
        highest-bidder: none,
        bid-count: u0,
        status: status-active,
        finalized: false
      }
    )
    
    ;; Index seller auction
    (map-set seller-auctions
      { seller: caller, index: (get total-auctions seller-stat) }
      { auction-id: auction-id }
    )
    
    ;; Update seller stats
    (map-set seller-stats
      { seller: caller }
      (merge seller-stat { total-auctions: (+ (get total-auctions seller-stat) u1) })
    )
    
    ;; Update global stats
    (var-set next-auction-id (+ auction-id u1))
    (var-set total-auctions-created (+ (var-get total-auctions-created) u1))
    
    (ok auction-id)
  )
)

;; Place bid on English auction
(define-public (place-bid (auction-id uint) (bid-amount uint))
  (let
    (
      (auction (unwrap! (map-get? auctions { auction-id: auction-id }) err-auction-not-found))
      (caller tx-sender)
      (current-bid (default-to { amount: u0, bid-time: u0, withdrawn: false }
        (map-get? bids { auction-id: auction-id, bidder: caller })))
      (bidder-stat (default-to { total-bids: u0, won-auctions: u0, total-spent: u0 }
        (map-get? bidder-stats { bidder: caller })))
      (required-bid (+ (get current-price auction) min-bid-increment))
    )
    (asserts! (is-eq (get status auction) status-active) err-auction-ended)
    (asserts! (<= stacks-block-height (get end-block auction)) err-auction-ended)
    (asserts! (>= bid-amount required-bid) err-bid-too-low)
    (asserts! (not (is-eq caller (get seller auction))) err-not-seller)
    
    ;; Transfer bid to escrow
    (try! (stx-transfer? bid-amount caller (as-contract tx-sender)))
    
    ;; Update auction
    (map-set auctions
      { auction-id: auction-id }
      (merge auction {
        current-price: bid-amount,
        highest-bidder: (some caller),
        bid-count: (+ (get bid-count auction) u1),
        end-block: (if (> (- (get end-block auction) stacks-block-height) anti-snipe-extension)
          (get end-block auction)
          (+ stacks-block-height anti-snipe-extension)
        )
      })
    )
    
    ;; Record bid
    (map-set bids
      { auction-id: auction-id, bidder: caller }
      {
        amount: bid-amount,
        bid-time: stacks-block-height,
        withdrawn: false
      }
    )
    
    ;; Record bid history
    (map-set bid-history
      { auction-id: auction-id, bid-index: (get bid-count auction) }
      {
        bidder: caller,
        amount: bid-amount,
        bid-time: stacks-block-height
      }
    )
    
    ;; Update escrow
    (map-set escrow-balances
      { auction-id: auction-id, bidder: caller }
      { amount: bid-amount }
    )
    
    ;; Update bidder stats
    (map-set bidder-stats
      { bidder: caller }
      (merge bidder-stat { total-bids: (+ (get total-bids bidder-stat) u1) })
    )
    
    (ok true)
  )
)

;; Finalize auction
(define-public (finalize-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (map-get? auctions { auction-id: auction-id }) err-auction-not-found))
      (caller tx-sender)
      (highest-bidder-principal (unwrap! (get highest-bidder auction) err-no-bids))
      (final-price (get current-price auction))
      (platform-fee (/ (* final-price (var-get platform-fee-percentage)) u100))
      (seller-amount (- final-price platform-fee))
      (seller-stat (unwrap! (map-get? seller-stats { seller: (get seller auction) }) err-auction-not-found))
      (bidder-stat (unwrap! (map-get? bidder-stats { bidder: highest-bidder-principal }) err-auction-not-found))
    )
    (asserts! (> stacks-block-height (get end-block auction)) err-auction-active)
    (asserts! (not (get finalized auction)) err-already-finalized)
    (asserts! (>= final-price (get reserve-price auction)) err-bid-too-low)
    
    ;; Transfer to seller
    (try! (as-contract (stx-transfer? seller-amount tx-sender (get seller auction))))
    
    ;; Transfer platform fee
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    ;; Update auction status
    (map-set auctions
      { auction-id: auction-id }
      (merge auction {
        status: status-finalized,
        finalized: true
      })
    )
    
    ;; Update seller stats
    (map-set seller-stats
      { seller: (get seller auction) }
      (merge seller-stat {
        successful-auctions: (+ (get successful-auctions seller-stat) u1),
        total-earned: (+ (get total-earned seller-stat) seller-amount)
      })
    )
    
    ;; Update bidder stats
    (map-set bidder-stats
      { bidder: highest-bidder-principal }
      (merge bidder-stat {
        won-auctions: (+ (get won-auctions bidder-stat) u1),
        total-spent: (+ (get total-spent bidder-stat) final-price)
      })
    )
    
    ;; Update global stats
    (var-set total-volume (+ (var-get total-volume) final-price))
    
    (ok true)
  )
)

;; Cancel auction (only if no bids)
(define-public (cancel-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (map-get? auctions { auction-id: auction-id }) err-auction-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get seller auction)) err-not-seller)
    (asserts! (is-eq (get bid-count auction) u0) err-cannot-cancel)
    (asserts! (is-eq (get status auction) status-active) err-auction-ended)
    
    (map-set auctions
      { auction-id: auction-id }
      (merge auction { status: status-cancelled })
    )
    
    (ok true)
  )
)

;; Withdraw outbid funds
(define-public (withdraw-bid (auction-id uint))
  (let
    (
      (auction (unwrap! (map-get? auctions { auction-id: auction-id }) err-auction-not-found))
      (caller tx-sender)
      (escrow (unwrap! (map-get? escrow-balances { auction-id: auction-id, bidder: caller }) err-no-bids))
      (is-highest-bidder (match (get highest-bidder auction)
        bidder (is-eq bidder caller)
        false
      ))
    )
    (asserts! (not is-highest-bidder) err-bid-too-low)
    (asserts! (> (get amount escrow) u0) err-no-bids)
    
    ;; Return funds
    (try! (as-contract (stx-transfer? (get amount escrow) tx-sender caller)))
    
    ;; Clear escrow
    (map-delete escrow-balances { auction-id: auction-id, bidder: caller })
    
    (ok true)
  )
)

;; Update auction end time (seller only, only if no bids)
(define-public (extend-auction (auction-id uint) (additional-blocks uint))
  (let
    (
      (auction (unwrap! (map-get? auctions { auction-id: auction-id }) err-auction-not-found))
      (caller tx-sender)
    )
    (asserts! (is-eq caller (get seller auction)) err-not-seller)
    (asserts! (is-eq (get bid-count auction) u0) err-cannot-cancel)
    (asserts! (is-eq (get status auction) status-active) err-auction-ended)
    
    (map-set auctions
      { auction-id: auction-id }
      (merge auction {
        end-block: (+ (get end-block auction) additional-blocks)
      })
    )
    
    (ok true)
  )
)

;; read only functions

;; Get auction info
(define-read-only (get-auction (auction-id uint))
  (ok (map-get? auctions { auction-id: auction-id }))
)

;; Get bid info
(define-read-only (get-bid (auction-id uint) (bidder principal))
  (ok (map-get? bids { auction-id: auction-id, bidder: bidder }))
)

;; Get bid history entry
(define-read-only (get-bid-history (auction-id uint) (bid-index uint))
  (ok (map-get? bid-history { auction-id: auction-id, bid-index: bid-index }))
)

;; Get escrow balance
(define-read-only (get-escrow-balance (auction-id uint) (bidder principal))
  (ok (map-get? escrow-balances { auction-id: auction-id, bidder: bidder }))
)

;; Get seller stats
(define-read-only (get-seller-stats (seller principal))
  (ok (map-get? seller-stats { seller: seller }))
)

;; Get bidder stats
(define-read-only (get-bidder-stats (bidder principal))
  (ok (map-get? bidder-stats { bidder: bidder }))
)

;; Get platform stats
(define-read-only (get-platform-stats)
  (ok {
    total-auctions: (var-get total-auctions-created),
    total-volume: (var-get total-volume),
    platform-fee: (var-get platform-fee-percentage)
  })
)

;; Check if auction is active
(define-read-only (is-auction-active (auction-id uint))
  (match (map-get? auctions { auction-id: auction-id })
    auction (ok (and
      (is-eq (get status auction) status-active)
      (<= stacks-block-height (get end-block auction))
    ))
    (ok false)
  )
)

;; Get seller auction by index
(define-read-only (get-seller-auction (seller principal) (index uint))
  (ok (map-get? seller-auctions { seller: seller, index: index }))
)
