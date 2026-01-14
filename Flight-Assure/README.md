# Travel Insurance Protocol Smart Contract

A blockchain-based travel insurance platform built on Stacks that enables travelers to purchase coverage, file claims for travel disruptions, and receive automated payouts through smart contracts.

## Overview

This protocol provides transparent, trustless insurance claim processing on the blockchain with support for multiple coverage tiers and various incident types including cancellations, delays, baggage issues, medical emergencies, and trip interruptions.

## Features

- Multiple coverage tiers (Basic, Standard, Premium)
- Automated claim processing for flight delays
- Support for five incident types
- Transparent premium calculation
- Configurable coverage rates per tier
- Policy cancellation with partial refunds
- Authorized claim processor system
- Comprehensive policy and claim tracking

## Coverage Tiers

### Basic Tier
- Cancellation: 50% coverage
- Delay: 10% coverage
- Baggage: 20% coverage
- Medical: 80% coverage
- Interruption: 40% coverage

### Standard Tier
- Cancellation: 75% coverage
- Delay: 20% coverage
- Baggage: 30% coverage
- Medical: 100% coverage
- Interruption: 60% coverage

### Premium Tier
- Cancellation: 100% coverage
- Delay: 30% coverage
- Baggage: 50% coverage
- Medical: 100% coverage
- Interruption: 80% coverage

## Policy Parameters

- Minimum premium: 100,000 microSTX
- Maximum coverage: 100,000,000,000 microSTX
- Trip duration: 1-365 days
- Claim window: 4,320 blocks after return date
- Maximum policies per user: 50
- Maximum claims per policy: 10

## Core Functions

### Public Functions

**buy-policy**
```clarity
(buy-policy (coverage uint) (departure uint) (return uint) (destination string) (tier uint))
```
Purchase a new travel insurance policy by specifying coverage amount, trip dates, destination, and coverage tier. Premium is automatically calculated and collected.

**file-claim**
```clarity
(file-claim (policy-id uint) (incident uint) (amount uint) (description string) (evidence string))
```
Submit a claim for a travel incident with supporting documentation. Claims must be filed within the claim window and cannot exceed the maximum payout for the incident type.

**review-claim**
```clarity
(review-claim (claim-id uint) (approve bool))
```
Approve or reject a pending claim. Only authorized processors or the protocol admin can review claims.

**pay-claim**
```clarity
(pay-claim (claim-id uint))
```
Process payment for an approved claim. Transfers funds from the treasury to the claimant.

**auto-pay-delay**
```clarity
(auto-pay-delay (claim-id uint))
```
Automatically process and pay flight delay claims without manual review.

**cancel-policy**
```clarity
(cancel-policy (policy-id uint))
```
Cancel an active policy before departure and receive a 50% refund of the premium.

**add-treasury-funds**
```clarity
(add-treasury-funds (amount uint))
```
Admin function to add funds to the protocol treasury.

**authorize-processor**
```clarity
(authorize-processor (processor principal))
```
Grant claim processing authorization to an address.

**revoke-processor**
```clarity
(revoke-processor (processor principal))
```
Remove claim processing authorization from an address.

### Read-Only Functions

**get-policy**
```clarity
(get-policy (policy-id uint))
```
Retrieve complete policy details by ID.

**get-claim**
```clarity
(get-claim (claim-id uint))
```
Retrieve complete claim details by ID.

**get-user-policies**
```clarity
(get-user-policies (user principal))
```
Get all policy IDs owned by a specific user.

**get-policy-claims**
```clarity
(get-policy-claims (policy-id uint))
```
Get all claim IDs associated with a policy.

**get-protocol-stats**
```clarity
(get-protocol-stats)
```
Retrieve protocol-wide statistics including total policies, claims, premiums collected, claims paid, and treasury balance.

**get-tier-rates**
```clarity
(get-tier-rates (tier uint))
```
Get coverage rates for a specific tier.

**quote-premium**
```clarity
(quote-premium (coverage uint) (departure uint) (return uint) (tier uint))
```
Calculate a premium quote without purchasing a policy.

**is-authorized**
```clarity
(is-authorized (processor principal))
```
Check if an address is authorized to process claims.

## Incident Types

1. Cancellation - Trip cancellation coverage
2. Delay - Flight/travel delay compensation
3. Baggage - Lost or delayed baggage coverage
4. Medical - Medical emergency coverage
5. Interruption - Trip interruption coverage

## Policy Status Codes

- Active (1): Policy is currently valid
- Expired (2): Policy has passed its return date
- Cancelled (3): Policy was cancelled by the holder
- Claimed (4): A claim has been filed against the policy

## Claim Status Codes

- Pending (1): Claim is awaiting review
- Approved (2): Claim has been approved but not paid
- Rejected (3): Claim was denied
- Paid (4): Claim has been paid out

## Premium Calculation

Premiums are calculated based on:
- Coverage amount
- Trip duration
- Selected tier

Base rates by tier:
- Basic: 50 basis points
- Standard: 75 basis points
- Premium: 100 basis points

Duration multipliers:
- 1-7 days: 1.0x
- 8-30 days: 1.5x
- 31+ days: 2.0x

## Error Codes

- ERR-UNAUTHORIZED-ACCESS (100): Caller lacks permission
- ERR-INVALID-POLICY-PARAMS (101): Invalid policy parameters
- ERR-POLICY-EXPIRED (102): Policy has expired
- ERR-INSUFFICIENT-TREASURY (103): Insufficient treasury funds
- ERR-DUPLICATE-CLAIM (104): Claim already exists
- ERR-INVALID-CLAIM-PARAMS (105): Invalid claim parameters
- ERR-CLAIM-WINDOW-EXPIRED (106): Claim filing window closed
- ERR-ALREADY-PROCESSED (107): Claim already processed
- ERR-INVALID-AMOUNT (108): Invalid amount specified
- ERR-POLICY-NOT-ACTIVE (109): Policy is not active
- ERR-INVALID-DATE-RANGE (110): Invalid trip dates
- ERR-POLICY-LIMIT-EXCEEDED (111): User policy limit reached
- ERR-CLAIM-LIMIT-EXCEEDED (112): Policy claim limit reached
- ERR-INVALID-PARAMETER (113): Invalid parameter provided
- ERR-INVALID-STRING-INPUT (114): Invalid string input

## Usage Examples

### Purchasing a Policy

```clarity
(contract-call? .travel-insurance buy-policy 
  u50000000        ;; 50 STX coverage
  u1000000         ;; departure block
  u1010000         ;; return block (approx 70 days later)
  "Paris, France"  ;; destination
  u2)              ;; standard tier
```

### Filing a Claim

```clarity
(contract-call? .travel-insurance file-claim
  u1                                    ;; policy ID
  u2                                    ;; delay incident
  u5000000                              ;; 5 STX claim amount
  "Flight delayed 6 hours"              ;; description
  "hash123...")                         ;; evidence hash
```

### Reviewing a Claim

```clarity
(contract-call? .travel-insurance review-claim u1 true)
```

### Paying a Claim

```clarity
(contract-call? .travel-insurance pay-claim u1)
```