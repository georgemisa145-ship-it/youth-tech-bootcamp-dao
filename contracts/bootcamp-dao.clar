;; Youth Tech Bootcamp DAO
;; A decentralized governance system for tech education, funding, and hiring

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-insufficient-tokens (err u103))
(define-constant err-already-voted (err u104))
(define-constant err-proposal-not-active (err u105))
(define-constant err-invalid-proposal (err u106))
(define-constant err-insufficient-funds (err u107))
(define-constant err-already-completed (err u108))
(define-constant err-already-exists (err u109))
(define-constant err-invalid-amount (err u110))
(define-constant err-quorum-not-met (err u111))
(define-constant err-proposal-failed (err u112))
(define-constant err-too-early (err u113))
(define-constant err-invalid-duration (err u114))

;; Token configuration
(define-constant min-proposal-tokens u1000)
(define-constant voting-period-blocks u1008) ;; ~7 days
(define-constant execution-delay-blocks u288) ;; ~2 days
(define-constant quorum-percentage u5) ;; 5% of total supply

;; Data Variables
(define-data-var total-token-supply uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var next-proposal-id uint u1)
(define-data-var next-bootcamp-id uint u1)
(define-data-var next-job-id uint u1)
(define-data-var next-instructor-id uint u1)

;; Data Maps

;; Token balances for governance
(define-map token-balances
  principal
  uint
)

;; Member profiles
(define-map members
  principal
  {
    joined-at: uint,
    bootcamps-completed: uint,
    reputation-score: uint,
    is-instructor: bool,
    is-employer: bool
  }
)

;; Proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: (string-ascii 20),
    amount: uint,
    recipient: (optional principal),
    created-at: uint,
    voting-ends-at: uint,
    execution-available-at: uint,
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    executed: bool,
    passed: bool
  }
)

;; Vote tracking
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, weight: uint }
)

;; Bootcamp records
(define-map bootcamps
  uint
  {
    name: (string-ascii 100),
    instructor: principal,
    start-block: uint,
    end-block: uint,
    max-participants: uint,
    current-participants: uint,
    cost-per-student: uint,
    curriculum-hash: (string-ascii 64),
    active: bool
  }
)

;; Bootcamp participants
(define-map bootcamp-participants
  { bootcamp-id: uint, participant: principal }
  {
    enrolled-at: uint,
    completed: bool,
    completion-block: uint,
    grade: uint,
    certificate-issued: bool
  }
)

;; Instructor certifications
(define-map instructors
  uint
  {
    address: principal,
    name: (string-ascii 50),
    specialization: (string-ascii 100),
    certified-at: uint,
    bootcamps-taught: uint,
    average-rating: uint,
    active: bool
  }
)

;; Job postings
(define-map job-postings
  uint
  {
    employer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    required-skills: (string-ascii 200),
    compensation-range: uint,
    stake-amount: uint,
    posted-at: uint,
    filled: bool,
    filled-by: (optional principal)
  }
)

;; Job applications
(define-map job-applications
  { job-id: uint, applicant: principal }
  {
    applied-at: uint,
    bootcamp-id: uint,
    status: (string-ascii 20)
  }
)

;; Scholarship allocations
(define-map scholarships
  principal
  {
    amount-allocated: uint,
    amount-used: uint,
    granted-at: uint,
    expires-at: uint
  }
)

;; Read-only functions

(define-read-only (get-token-balance (account principal))
  (default-to u0 (map-get? token-balances account))
)

(define-read-only (get-total-supply)
  (var-get total-token-supply)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-member-info (member principal))
  (map-get? members member)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-bootcamp (bootcamp-id uint))
  (map-get? bootcamps bootcamp-id)
)

(define-read-only (get-participant-record (bootcamp-id uint) (participant principal))
  (map-get? bootcamp-participants { bootcamp-id: bootcamp-id, participant: participant })
)

(define-read-only (get-instructor (instructor-id uint))
  (map-get? instructors instructor-id)
)

(define-read-only (get-job-posting (job-id uint))
  (map-get? job-postings job-id)
)

(define-read-only (get-application (job-id uint) (applicant principal))
  (map-get? job-applications { job-id: job-id, applicant: applicant })
)

(define-read-only (get-scholarship (recipient principal))
  (map-get? scholarships recipient)
)

(define-read-only (calculate-quorum)
  (/ (* (var-get total-token-supply) quorum-percentage) u100)
)

(define-read-only (is-proposal-active (proposal-id uint) (current-height uint))
  (match (map-get? proposals proposal-id)
    proposal (and 
      (< current-height (get voting-ends-at proposal))
      (not (get executed proposal))
    )
    false
  )
)

(define-read-only (can-execute-proposal (proposal-id uint) (current-height uint))
  (match (map-get? proposals proposal-id)
    proposal (and
      (>= current-height (get execution-available-at proposal))
      (not (get executed proposal))
      (>= (+ (get votes-for proposal) (get votes-against proposal)) (calculate-quorum))
      (> (get votes-for proposal) (get votes-against proposal))
    )
    false
  )
)

;; Public functions

;; Member registration
(define-public (register-member)
  (let ((existing-member (map-get? members tx-sender)))
    (if (is-some existing-member)
      err-already-exists
      (begin
        (map-set members tx-sender {
          joined-at: stacks-block-height,
          bootcamps-completed: u0,
          reputation-score: u100,
          is-instructor: false,
          is-employer: false
        })
        (ok true)
      )
    )
  )
)

;; Token minting (for governance rewards)
(define-public (mint-tokens (recipient principal) (amount uint))
  (let (
    (current-balance (get-token-balance recipient))
    (new-supply (+ (var-get total-token-supply) amount))
  )
    (if (is-eq tx-sender contract-owner)
      (begin
        (map-set token-balances recipient (+ current-balance amount))
        (var-set total-token-supply new-supply)
        (ok true)
      )
      err-owner-only
    )
  )
)

;; Token transfer
(define-public (transfer-tokens (recipient principal) (amount uint))
  (let (
    (sender-balance (get-token-balance tx-sender))
    (recipient-balance (get-token-balance recipient))
  )
    (if (>= sender-balance amount)
      (begin
        (map-set token-balances tx-sender (- sender-balance amount))
        (map-set token-balances recipient (+ recipient-balance amount))
        (ok true)
      )
      err-insufficient-tokens
    )
  )
)

;; Deposit funds to treasury
(define-public (deposit-to-treasury (amount uint))
  (begin
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Create proposal
(define-public (create-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (proposal-type (string-ascii 20))
  (amount uint)
  (recipient (optional principal))
)
  (let (
    (proposer-balance (get-token-balance tx-sender))
    (proposal-id (var-get next-proposal-id))
    (voting-ends (+ stacks-block-height voting-period-blocks))
    (execution-available (+ voting-ends execution-delay-blocks))
  )
    (if (>= proposer-balance min-proposal-tokens)
      (begin
        (map-set proposals proposal-id {
          proposer: tx-sender,
          title: title,
          description: description,
          proposal-type: proposal-type,
          amount: amount,
          recipient: recipient,
          created-at: stacks-block-height,
          voting-ends-at: voting-ends,
          execution-available-at: execution-available,
          votes-for: u0,
          votes-against: u0,
          total-voters: u0,
          executed: false,
          passed: false
        })
        (var-set next-proposal-id (+ proposal-id u1))
        (ok proposal-id)
      )
      err-insufficient-tokens
    )
  )
)

;; Cast vote
(define-public (cast-vote (proposal-id uint) (vote-for bool))
  (let (
    (voter-tokens (get-token-balance tx-sender))
    (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
    (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
  )
    (if (is-some existing-vote)
      err-already-voted
      (if (not (is-proposal-active proposal-id stacks-block-height))
        err-proposal-not-active
        (begin
          (map-set votes 
            { proposal-id: proposal-id, voter: tx-sender }
            { vote: vote-for, weight: voter-tokens }
          )
          (map-set proposals proposal-id
            (merge proposal {
              votes-for: (if vote-for 
                (+ (get votes-for proposal) voter-tokens)
                (get votes-for proposal)
              ),
              votes-against: (if vote-for
                (get votes-against proposal)
                (+ (get votes-against proposal) voter-tokens)
              ),
              total-voters: (+ (get total-voters proposal) u1)
            })
          )
          (ok true)
        )
      )
    )
  )
)

;; Execute proposal
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
  )
    (if (can-execute-proposal proposal-id stacks-block-height)
      (begin
        (and (is-eq (get proposal-type proposal) "funding")
          (is-ok (execute-funding-proposal proposal-id proposal))
        )
        (map-set proposals proposal-id
          (merge proposal {
            executed: true,
            passed: true
          })
        )
        (ok true)
      )
      err-unauthorized
    )
  )
)

;; Private helper for funding proposals
(define-private (execute-funding-proposal (proposal-id uint) (proposal (tuple 
  (proposer principal) (title (string-ascii 100)) (description (string-ascii 500))
  (proposal-type (string-ascii 20)) (amount uint) (recipient (optional principal))
  (created-at uint) (voting-ends-at uint) (execution-available-at uint)
  (votes-for uint) (votes-against uint) (total-voters uint)
  (executed bool) (passed bool)
)))
  (let (
    (amount-to-send (get amount proposal))
    (recipient-addr (unwrap! (get recipient proposal) err-invalid-proposal))
  )
    (if (>= (var-get treasury-balance) amount-to-send)
      (begin
        (var-set treasury-balance (- (var-get treasury-balance) amount-to-send))
        (ok true)
      )
      err-insufficient-funds
    )
  )
)

;; Create bootcamp
(define-public (create-bootcamp
  (name (string-ascii 100))
  (start-block uint)
  (end-block uint)
  (max-participants uint)
  (cost-per-student uint)
  (curriculum-hash (string-ascii 64))
)
  (let (
    (bootcamp-id (var-get next-bootcamp-id))
    (member-info (unwrap! (map-get? members tx-sender) err-unauthorized))
  )
    (if (get is-instructor member-info)
      (begin
        (map-set bootcamps bootcamp-id {
          name: name,
          instructor: tx-sender,
          start-block: start-block,
          end-block: end-block,
          max-participants: max-participants,
          current-participants: u0,
          cost-per-student: cost-per-student,
          curriculum-hash: curriculum-hash,
          active: true
        })
        (var-set next-bootcamp-id (+ bootcamp-id u1))
        (ok bootcamp-id)
      )
      err-unauthorized
    )
  )
)

;; Enroll in bootcamp
(define-public (enroll-in-bootcamp (bootcamp-id uint))
  (let (
    (bootcamp (unwrap! (map-get? bootcamps bootcamp-id) err-not-found))
    (existing-enrollment (map-get? bootcamp-participants 
      { bootcamp-id: bootcamp-id, participant: tx-sender }))
  )
    (if (is-some existing-enrollment)
      err-already-exists
      (if (< (get current-participants bootcamp) (get max-participants bootcamp))
        (begin
          (map-set bootcamp-participants
            { bootcamp-id: bootcamp-id, participant: tx-sender }
            {
              enrolled-at: stacks-block-height,
              completed: false,
              completion-block: u0,
              grade: u0,
              certificate-issued: false
            }
          )
          (map-set bootcamps bootcamp-id
            (merge bootcamp {
              current-participants: (+ (get current-participants bootcamp) u1)
            })
          )
          (ok true)
        )
        err-unauthorized
      )
    )
  )
)

;; Complete bootcamp (instructor only)
(define-public (mark-bootcamp-complete 
  (bootcamp-id uint) 
  (participant principal) 
  (grade uint)
)
  (let (
    (bootcamp (unwrap! (map-get? bootcamps bootcamp-id) err-not-found))
    (participant-record (unwrap! (map-get? bootcamp-participants 
      { bootcamp-id: bootcamp-id, participant: participant }) err-not-found))
    (member-info (unwrap! (map-get? members participant) err-not-found))
  )
    (if (is-eq tx-sender (get instructor bootcamp))
      (if (get completed participant-record)
        err-already-completed
        (begin
          (map-set bootcamp-participants
            { bootcamp-id: bootcamp-id, participant: participant }
            (merge participant-record {
              completed: true,
              completion-block: stacks-block-height,
              grade: grade,
              certificate-issued: true
            })
          )
          (map-set members participant
            (merge member-info {
              bootcamps-completed: (+ (get bootcamps-completed member-info) u1),
              reputation-score: (+ (get reputation-score member-info) grade)
            })
          )
          (try! (mint-tokens participant (* grade u10)))
          (ok true)
        )
      )
      err-unauthorized
    )
  )
)

;; Register as instructor
(define-public (register-instructor 
  (name (string-ascii 50))
  (specialization (string-ascii 100))
)
  (let (
    (instructor-id (var-get next-instructor-id))
    (member-info (unwrap! (map-get? members tx-sender) err-unauthorized))
  )
    (begin
      (map-set instructors instructor-id {
        address: tx-sender,
        name: name,
        specialization: specialization,
        certified-at: stacks-block-height,
        bootcamps-taught: u0,
        average-rating: u0,
        active: true
      })
      (map-set members tx-sender
        (merge member-info { is-instructor: true })
      )
      (var-set next-instructor-id (+ instructor-id u1))
      (ok instructor-id)
    )
  )
)

;; Post job opening
(define-public (post-job
  (title (string-ascii 100))
  (description (string-ascii 500))
  (required-skills (string-ascii 200))
  (compensation-range uint)
  (stake-amount uint)
)
  (let (
    (job-id (var-get next-job-id))
    (member-info (unwrap! (map-get? members tx-sender) err-unauthorized))
  )
    (if (get is-employer member-info)
      (begin
        (map-set job-postings job-id {
          employer: tx-sender,
          title: title,
          description: description,
          required-skills: required-skills,
          compensation-range: compensation-range,
          stake-amount: stake-amount,
          posted-at: stacks-block-height,
          filled: false,
          filled-by: none
        })
        (var-set next-job-id (+ job-id u1))
        (ok job-id)
      )
      err-unauthorized
    )
  )
)

;; Apply to job
(define-public (apply-to-job (job-id uint) (bootcamp-id uint))
  (let (
    (job (unwrap! (map-get? job-postings job-id) err-not-found))
    (participant-record (unwrap! (map-get? bootcamp-participants 
      { bootcamp-id: bootcamp-id, participant: tx-sender }) err-not-found))
  )
    (if (get completed participant-record)
      (begin
        (map-set job-applications
          { job-id: job-id, applicant: tx-sender }
          {
            applied-at: stacks-block-height,
            bootcamp-id: bootcamp-id,
            status: "pending"
          }
        )
        (ok true)
      )
      err-unauthorized
    )
  )
)

;; Hire candidate
(define-public (hire-candidate (job-id uint) (candidate principal))
  (let (
    (job (unwrap! (map-get? job-postings job-id) err-not-found))
    (application (unwrap! (map-get? job-applications 
      { job-id: job-id, applicant: candidate }) err-not-found))
  )
    (if (is-eq tx-sender (get employer job))
      (begin
        (map-set job-postings job-id
          (merge job {
            filled: true,
            filled-by: (some candidate)
          })
        )
        (map-set job-applications
          { job-id: job-id, applicant: candidate }
          (merge application { status: "accepted" })
        )
        (ok true)
      )
      err-unauthorized
    )
  )
)

;; Grant scholarship
(define-public (grant-scholarship 
  (recipient principal) 
  (amount uint)
  (duration-blocks uint)
)
  (let (
    (existing-scholarship (map-get? scholarships recipient))
  )
    (if (is-eq tx-sender contract-owner)
      (begin
        (map-set scholarships recipient {
          amount-allocated: amount,
          amount-used: u0,
          granted-at: stacks-block-height,
          expires-at: (+ stacks-block-height duration-blocks)
        })
        (ok true)
      )
      err-owner-only
    )
  )
)

;; Register as employer
(define-public (register-employer)
  (let (
    (member-info (unwrap! (map-get? members tx-sender) err-unauthorized))
  )
    (begin
      (map-set members tx-sender
        (merge member-info { is-employer: true })
      )
      (ok true)
    )
  )
)

