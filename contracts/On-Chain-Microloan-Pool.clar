(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INSUFFICIENT-FUNDS (err u101))
(define-constant ERR-LOAN-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-REPAID (err u103))
(define-constant ERR-LOAN-OVERDUE (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-ALREADY-EXISTS (err u106))

(define-constant ERR-INSURANCE-NOT-FOUND (err u107))
(define-constant ERR-INSUFFICIENT-INSURANCE (err u108))

(define-constant ERR-EXTENSION-NOT-ALLOWED (err u109))
(define-constant ERR-EXTENSION-LIMIT-REACHED (err u110))
(define-constant EXTENSION-FEE-RATE  u100)
(define-constant MAX-EXTENSIONS u2)
(define-constant EXTENSION-DURATION-BLOCKS  u144)

(define-constant ERR-REFERRAL-CODE-EXISTS (err u111))
(define-constant ERR-INVALID-REFERRAL-CODE (err u112))
(define-constant ERR-SELF-REFERRAL (err u113))
(define-constant ERR-NO-REWARDS (err u114))
(define-constant REFERRAL-REWARD-RATE u250)

(define-data-var total-insurance-pool uint u0)
(define-data-var insurance-premium-rate uint u200)

(define-data-var total-pool-balance uint u0)
(define-data-var next-loan-id uint u1)
(define-data-var platform-fee uint u50)

(define-map pool-contributions principal uint)
(define-map user-reputation principal uint)

(define-map loans
  uint
  {
    borrower: principal,
    amount: uint,
    interest-rate: uint,
    duration-blocks: uint,
    start-block: uint,
    repaid: bool,
    collateral: uint
  }
)

(define-map loan-repayments
  uint
  {
    total-repaid: uint,
    last-payment-block: uint
  }
)

(define-public (contribute-to-pool (amount uint))
  (let ((current-contribution (default-to u0 (map-get? pool-contributions tx-sender))))
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
    (map-set pool-contributions tx-sender (+ current-contribution amount))
    (map-set user-reputation tx-sender (+ (get-reputation tx-sender) u1))
    (ok amount)
  )
)

(define-public (request-loan (amount uint) (duration-blocks uint) (collateral uint))
  (let (
    (loan-id (var-get next-loan-id))
    (interest-rate (calculate-interest-rate tx-sender amount))
    (current-block stacks-block-height)
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> duration-blocks u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (var-get total-pool-balance)) ERR-INSUFFICIENT-FUNDS)
    (asserts! (>= collateral (/ amount u2)) ERR-INSUFFICIENT-FUNDS)
    
    (try! (stx-transfer? collateral tx-sender (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    (map-set loans loan-id {
      borrower: tx-sender,
      amount: amount,
      interest-rate: interest-rate,
      duration-blocks: duration-blocks,
      start-block: current-block,
      repaid: false,
      collateral: collateral
    })
    
    (map-set loan-repayments loan-id {
      total-repaid: u0,
      last-payment-block: current-block
    })
    
    (var-set total-pool-balance (- (var-get total-pool-balance) amount))
    (var-set next-loan-id (+ loan-id u1))
    (ok loan-id)
  )
)

(define-public (repay-loan (loan-id uint) (amount uint))
  (let (
    (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (repayment (unwrap! (map-get? loan-repayments loan-id) ERR-LOAN-NOT-FOUND))
    (total-owed (calculate-total-owed loan-id))
    (new-total-repaid (+ (get total-repaid repayment) amount))
  )
    (asserts! (is-eq (get borrower loan) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get repaid loan)) ERR-ALREADY-REPAID)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set loan-repayments loan-id {
      total-repaid: new-total-repaid,
      last-payment-block: stacks-block-height
    })
    
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
    
    (if (>= new-total-repaid total-owed)
      (begin
        (map-set loans loan-id (merge loan { repaid: true }))
        (try! (as-contract (stx-transfer? (get collateral loan) tx-sender (get borrower loan))))
        (map-set user-reputation tx-sender (+ (get-reputation tx-sender) u2))
        (ok { status: "fully-repaid", remaining: u0 })
      )
      (ok { status: "partial-payment", remaining: (- total-owed new-total-repaid) })
    )
  )
)

(define-public (liquidate-loan (loan-id uint))
  (let ((loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND)))
    (asserts! (not (get repaid loan)) ERR-ALREADY-REPAID)
    (asserts! (is-loan-overdue loan-id) ERR-LOAN-OVERDUE)
    
    (map-set loans loan-id (merge loan { repaid: true }))
    (var-set total-pool-balance (+ (var-get total-pool-balance) (get collateral loan)))
    (map-set user-reputation (get borrower loan) (max u0 (- (get-reputation (get borrower loan)) u3)))
    (ok (get collateral loan))
  )
)

(define-public (withdraw-contribution (amount uint))
  (let ((contribution (default-to u0 (map-get? pool-contributions tx-sender))))
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= contribution amount) ERR-INSUFFICIENT-FUNDS)
    (asserts! (>= (var-get total-pool-balance) amount) ERR-INSUFFICIENT-FUNDS)
    
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (var-set total-pool-balance (- (var-get total-pool-balance) amount))
    (map-set pool-contributions tx-sender (- contribution amount))
    (ok amount)
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee u500) ERR-INVALID-AMOUNT)
    (var-set platform-fee new-fee)
    (ok new-fee)
  )
)

(define-read-only (get-loan-details (loan-id uint))
  (map-get? loans loan-id)
)

(define-read-only (get-loan-repayment (loan-id uint))
  (map-get? loan-repayments loan-id)
)

(define-read-only (get-pool-balance)
  (var-get total-pool-balance)
)

(define-read-only (get-user-contribution (user principal))
  (default-to u0 (map-get? pool-contributions user))
)

(define-read-only (get-reputation (user principal))
  (default-to u0 (map-get? user-reputation user))
)

(define-read-only (calculate-total-owed (loan-id uint))
  (match (map-get? loans loan-id)
    loan (let (
      (principal-amount (get amount loan))
      (interest (/ (* principal-amount (get interest-rate loan)) u10000))
    )
      (+ principal-amount interest)
    )
    u0
  )
)

(define-read-only (calculate-interest-rate (borrower principal) (amount uint))
  (let ((reputation (get-reputation borrower)))
    (if (>= reputation u5)
      u500
      (if (>= reputation u3)
        u750
        u1000
      )
    )
  )
)

(define-read-only (is-loan-overdue (loan-id uint))
  (match (map-get? loans loan-id)
    loan (let (
      (due-block (+ (get start-block loan) (get duration-blocks loan)))
    )
      (> stacks-block-height due-block)
    )
    false
  )
)

(define-read-only (get-borrower-loans (borrower principal))
  (let ((loan-ids (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10)))
    (filter is-borrower-loan 
      (map get-loan-with-id loan-ids)
    )
  )
)

(define-private (get-loan-with-id (loan-id uint))
  { loan-id: loan-id, loan: (map-get? loans loan-id) }
)

(define-private (is-borrower-loan (loan-entry { loan-id: uint, loan: (optional { borrower: principal, amount: uint, interest-rate: uint, duration-blocks: uint, start-block: uint, repaid: bool, collateral: uint }) }))
  (match (get loan loan-entry)
    loan-data (is-eq (get borrower loan-data) tx-sender)
    false
  )
)

(define-private (max (a uint) (b uint))
  (if (> a b) a b)
)



(define-map insurance-contributions principal uint)
(define-map loan-insurance 
  uint 
  { 
    insured-amount: uint,
    premium-paid: uint,
    expiry-block: uint 
  }
)

(define-public (contribute-to-insurance (amount uint))
  (let ((current-contribution (default-to u0 (map-get? insurance-contributions tx-sender))))
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set total-insurance-pool (+ (var-get total-insurance-pool) amount))
    (map-set insurance-contributions tx-sender (+ current-contribution amount))
    (ok amount)
  )
)

(define-public (withdraw-insurance-contribution (amount uint))
  (let ((contribution (default-to u0 (map-get? insurance-contributions tx-sender))))
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= contribution amount) ERR-INSUFFICIENT-FUNDS)
    (asserts! (>= (var-get total-insurance-pool) amount) ERR-INSUFFICIENT-FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    (var-set total-insurance-pool (- (var-get total-insurance-pool) amount))
    (map-set insurance-contributions tx-sender (- contribution amount))
    (ok amount)
  )
)

(define-public (purchase-loan-insurance (loan-id uint))
  (let (
    (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (premium (/ (* (get amount loan) (var-get insurance-premium-rate)) u10000))
    (expiry-block (+ (get start-block loan) (get duration-blocks loan)))
  )
    (asserts! (is-eq (get borrower loan) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get repaid loan)) ERR-ALREADY-REPAID)
    (asserts! (<= premium (var-get total-insurance-pool)) ERR-INSUFFICIENT-INSURANCE)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (var-set total-insurance-pool (+ (var-get total-insurance-pool) premium))
    
    (map-set loan-insurance loan-id {
      insured-amount: (get amount loan),
      premium-paid: premium,
      expiry-block: expiry-block
    })
    (ok premium)
  )
)

(define-public (claim-insurance (loan-id uint))
  (let (
    (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (insurance (unwrap! (map-get? loan-insurance loan-id) ERR-INSURANCE-NOT-FOUND))
  )
    (asserts! (is-loan-overdue loan-id) ERR-LOAN-OVERDUE)
    (asserts! (not (get repaid loan)) ERR-ALREADY-REPAID)
    (asserts! (>= stacks-block-height (get expiry-block insurance)) ERR-LOAN-OVERDUE)
    
    (map-set loans loan-id (merge loan { repaid: true }))
    (try! (as-contract (stx-transfer? (get collateral loan) tx-sender (get borrower loan))))
    (var-set total-insurance-pool (- (var-get total-insurance-pool) (get insured-amount insurance)))
    (var-set total-pool-balance (+ (var-get total-pool-balance) (get insured-amount insurance)))
    (ok (get insured-amount insurance))
  )
)

(define-read-only (get-insurance-pool-balance)
  (var-get total-insurance-pool)
)

(define-read-only (get-insurance-contribution (user principal))
  (default-to u0 (map-get? insurance-contributions user))
)

(define-read-only (get-loan-insurance-details (loan-id uint))
  (map-get? loan-insurance loan-id)
)

(define-read-only (calculate-insurance-premium (loan-amount uint))
  (/ (* loan-amount (var-get insurance-premium-rate)) u10000)
)

(define-map loan-extensions
  uint
  {
    extensions-used: uint,
    total-extension-blocks: uint,
    total-fees-paid: uint
  }
)

(define-public (request-loan-extension (loan-id uint))
  (let (
    (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (extension-data (default-to { extensions-used: u0, total-extension-blocks: u0, total-fees-paid: u0 } 
                                 (map-get? loan-extensions loan-id)))
    (extension-fee (/ (* (get amount loan) EXTENSION-FEE-RATE) u10000))
    (blocks-until-due (- (+ (get start-block loan) (get duration-blocks loan) (get total-extension-blocks extension-data)) 
                         stacks-block-height))
  )
    (asserts! (is-eq (get borrower loan) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get repaid loan)) ERR-ALREADY-REPAID)
    (asserts! (< (get extensions-used extension-data) MAX-EXTENSIONS) ERR-EXTENSION-LIMIT-REACHED)
    (asserts! (<= blocks-until-due u288) ERR-EXTENSION-NOT-ALLOWED)
    (asserts! (> blocks-until-due u0) ERR-EXTENSION-NOT-ALLOWED)
    
    (try! (stx-transfer? extension-fee tx-sender (as-contract tx-sender)))
    (var-set total-pool-balance (+ (var-get total-pool-balance) extension-fee))
    
    (map-set loan-extensions loan-id {
      extensions-used: (+ (get extensions-used extension-data) u1),
      total-extension-blocks: (+ (get total-extension-blocks extension-data) EXTENSION-DURATION-BLOCKS),
      total-fees-paid: (+ (get total-fees-paid extension-data) extension-fee)
    })
    
    (ok { 
      new-due-block: (+ (get start-block loan) (get duration-blocks loan) 
                        (+ (get total-extension-blocks extension-data) EXTENSION-DURATION-BLOCKS)),
      fee-paid: extension-fee,
      extensions-remaining: (- MAX-EXTENSIONS (+ (get extensions-used extension-data) u1))
    })
  )
)

(define-read-only (get-loan-extension-details (loan-id uint))
  (map-get? loan-extensions loan-id)
)

(define-read-only (get-effective-due-block (loan-id uint))
  (match (map-get? loans loan-id)
    loan (let (
      (extension-data (default-to { extensions-used: u0, total-extension-blocks: u0, total-fees-paid: u0 } 
                                   (map-get? loan-extensions loan-id)))
    )
      (+ (get start-block loan) (get duration-blocks loan) (get total-extension-blocks extension-data))
    )
    u0
  )
)

(define-read-only (can-request-extension (loan-id uint))
  (match (map-get? loans loan-id)
    loan (let (
      (extension-data (default-to { extensions-used: u0, total-extension-blocks: u0, total-fees-paid: u0 } 
                                   (map-get? loan-extensions loan-id)))
      (blocks-until-due (- (+ (get start-block loan) (get duration-blocks loan) (get total-extension-blocks extension-data)) 
                           stacks-block-height))
    )
      (and
        (not (get repaid loan))
        (< (get extensions-used extension-data) MAX-EXTENSIONS)
        (<= blocks-until-due u288)
        (> blocks-until-due u0)
      )
    )
    false
  )
)

(define-map referral-codes (string-ascii 20) principal)
(define-map user-referral-code principal (string-ascii 20))
(define-map referral-rewards principal uint)
(define-map loan-referrals uint principal)
(define-map referral-stats principal { total-referrals: uint, successful-referrals: uint })

(define-public (register-referral-code (code (string-ascii 20)))
  (begin
    (asserts! (is-none (map-get? referral-codes code)) ERR-REFERRAL-CODE-EXISTS)
    (asserts! (> (len code) u3) ERR-INVALID-AMOUNT)
    (map-set referral-codes code tx-sender)
    (map-set user-referral-code tx-sender code)
    (map-set referral-stats tx-sender { total-referrals: u0, successful-referrals: u0 })
    (ok code)
  )
)

(define-public (request-loan-with-referral (amount uint) (duration-blocks uint) (collateral uint) (referral-code (string-ascii 20)))
  (let (
    (loan-id (var-get next-loan-id))
    (interest-rate (calculate-interest-rate tx-sender amount))
    (current-block stacks-block-height)
    (referrer (unwrap! (map-get? referral-codes referral-code) ERR-INVALID-REFERRAL-CODE))
  )
    (asserts! (not (is-eq referrer tx-sender)) ERR-SELF-REFERRAL)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (> duration-blocks u0) ERR-INVALID-AMOUNT)
    (asserts! (<= amount (var-get total-pool-balance)) ERR-INSUFFICIENT-FUNDS)
    (asserts! (>= collateral (/ amount u2)) ERR-INSUFFICIENT-FUNDS)
    
    (try! (stx-transfer? collateral tx-sender (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    (map-set loans loan-id {
      borrower: tx-sender,
      amount: amount,
      interest-rate: interest-rate,
      duration-blocks: duration-blocks,
      start-block: current-block,
      repaid: false,
      collateral: collateral
    })
    
    (map-set loan-repayments loan-id { total-repaid: u0, last-payment-block: current-block })
    (map-set loan-referrals loan-id referrer)
    
    (let ((stats (default-to { total-referrals: u0, successful-referrals: u0 } (map-get? referral-stats referrer))))
      (map-set referral-stats referrer (merge stats { total-referrals: (+ (get total-referrals stats) u1) }))
    )
    
    (var-set total-pool-balance (- (var-get total-pool-balance) amount))
    (var-set next-loan-id (+ loan-id u1))
    (ok { loan-id: loan-id, referrer: referrer })
  )
)

(define-public (claim-referral-rewards)
  (let ((rewards (default-to u0 (map-get? referral-rewards tx-sender))))
    (asserts! (> rewards u0) ERR-NO-REWARDS)
    (try! (as-contract (stx-transfer? rewards tx-sender tx-sender)))
    (map-set referral-rewards tx-sender u0)
    (ok rewards)
  )
)

(define-public (process-referral-reward (loan-id uint))
  (let (
    (loan (unwrap! (map-get? loans loan-id) ERR-LOAN-NOT-FOUND))
    (referrer (unwrap! (map-get? loan-referrals loan-id) ERR-INVALID-REFERRAL-CODE))
    (reward-amount (/ (* (get amount loan) REFERRAL-REWARD-RATE) u10000))
  )
    (asserts! (get repaid loan) ERR-ALREADY-REPAID)
    (let (
      (current-rewards (default-to u0 (map-get? referral-rewards referrer)))
      (stats (default-to { total-referrals: u0, successful-referrals: u0 } (map-get? referral-stats referrer)))
    )
      (map-set referral-rewards referrer (+ current-rewards reward-amount))
      (map-set referral-stats referrer (merge stats { successful-referrals: (+ (get successful-referrals stats) u1) }))
      (ok reward-amount)
    )
  )
)

(define-read-only (get-referral-code (user principal))
  (map-get? user-referral-code user)
)

(define-read-only (get-referral-rewards (user principal))
  (default-to u0 (map-get? referral-rewards user))
)

(define-read-only (get-referral-stats (user principal))
  (map-get? referral-stats user)
)

(define-read-only (get-loan-referrer (loan-id uint))
  (map-get? loan-referrals loan-id)
)