# Retention Agent for Agentforce

A prototype service agent for a language-learning subscription. It verifies the customer, answers policy
questions with grounding, **always presents a retention offer before processing a cancellation**, and hands
off to a human with a summary, respecting business hours. It answers in Spanish, Portuguese and English.

Built on Salesforce Agentforce (Agent Script), Apex invocable actions, Custom Metadata, an Agentforce Data
Library on Data Cloud, and Messaging for In-App and Web. It was built and tested in a Developer Edition org.
It is a reference prototype, not a production system.

## The key design decision

The LLM is not trusted with the business rule. The rule "offer before cancel" is enforced twice:

1. **Agent Script.** The cancel action is only visible to the model after the reply that contains the offer
   has been delivered (`available when offer_delivered == True`, set in `after_reasoning`, so it cannot happen
   in the same turn).
2. **Apex.** `ProcessCancellation` recomputes eligibility from the database and refuses if no offer was
   presented in the last 24 hours.

If a prompt injection convinces the model, the server still says no. The server guarantees that an offer was
*registered*; whether the customer actually *declined* it is interpreted by the LLM.

## How it works

```
Messaging for In-App and Web
          |
   Agent (Agent Script)
     router --> identity --> retention
           \--> faq         (Data Library, hybrid search on Data Cloud)
           \--> escalation  (Omni-Channel flow --> queue)
          |
   Apex @InvocableMethod actions  (the rules live here)
          |
   Contact, Lead, Subscription__c, Retention_Offer__c, Retention_Rule__mdt, Case
```

A cancellation goes like this: the customer asks to cancel, the agent looks the customer up by phone, verifies
the email, asks for the reason, fetches and registers an offer, presents it, and then either applies it (accept)
or processes the cancellation (decline).

### Design notes
- **The model never picks record ids.** Contact and offer ids come from session variables set by actions.
- **The offer is fetched deterministically** as soon as a reason is known; it does not depend on the model
  remembering to call a tool.
- **Rules decide *which* offer, never *whether* there is one.** If no rule matches, a default applies.
- **Verification state lives on the Contact**, so opening a new chat does not reset the attempt counter.
- **Least privilege.** The agent has its own user and a minimal permission set. Queries run in user mode;
  system mode is used only for the verification counters, creating the Case, and reading configuration.

## Retention rules

Stored in Custom Metadata (`Retention_Rule__mdt`) so the business can change them in Setup without a deploy.
The lowest priority number that matches plan, reason and tenure wins.

| Priority | Plan | Reason | Min tenure | Offer |
|---|---|---|---|---|
| 10 | Monthly | Price | 12 months | 50% off, 3 months |
| 20 | Monthly | Price | 0 | 30% off, 3 months |
| 30 | Monthly | No Time | 0 | Pause 2 months |
| 40 | Monthly | Not Using | 0 | Pause 1 month |
| 90 | Monthly | Any | 0 | 30% off, 3 months |
| 10 | Annual | Price | 12 months | 40% off, 12 months |
| 30 | Annual | No Time | 0 | Pause 3 months |
| 90 | Annual | Any | 0 | Pause 1 month |

The percentages and durations are **sample values**.

Guardrails in code: a rule is ignored if it gives more than 50% off, a discount longer than 12 months, or a
pause longer than 3 months. The first offer of the day stands, so changing the reason does not produce a better
one. A customer who accepted an offer in the last 365 days, or whose plan is already paused, gets no offer and
can cancel directly. Each offer records its reason and the rule that produced it, so acceptance can be measured.

## Apex actions

| Class | Responsibility | Key rule |
|---|---|---|
| `FindCustomerByPhone` | Find a Contact, else a Lead, by phone | Never guesses between several matches |
| `VerifyIdentity` | Compare the email | 3 attempts, then a 30 minute lock; never returns the stored email |
| `GetRetentionOffer` | Choose and register the offer | Uses `RetentionRules`; reuses the open offer of the day |
| `AcceptRetentionOffer` | Apply an accepted offer | Only the customer's own, recent offer |
| `ProcessCancellation` | Move to `Pending Cancellation` | Refuses without a presented offer |
| `RequestHumanHelp` | Create a Case with the summary | Checks business hours |
| `RetentionEligibility` | Decide *whether* an offer is required | Single source of truth |
| `RetentionRules` | Decide *which* offer | Guardrails and default offer |
| `RetentionDataFactory` | Demo and test data | |

## Repository layout

| Path | Content |
|---|---|
| `force-app` | Objects, tabs, app, layouts, permission sets, Apex, retention rules |
| `force-app-agent` | Agent Script bundle and the Testing Center test definition |
| `force-app-channel` | Omni-Channel routing flow, queue, routing config, business hours, presence status |
| `specs` | Testing Center test spec (20 cases) |
| `scripts/apex` | Seed data, sample data, reset script |
| `docs/policies` | Sample policy and FAQ document used for grounding |

## Setup

### Prerequisites
- A Salesforce org with Agentforce and Data Cloud (an Agentforce Developer Edition works).
- In Setup, enable Einstein, Agentforce, Data Cloud, Messaging and Omni-Channel.
- Salesforce CLI (`sf`) with the agent commands, and an authenticated org:
  ```
  sf org login web --alias retention --set-default
  ```

### 1. Data model, Apex, tabs and channel metadata
```
sf project deploy start --source-dir force-app --source-dir force-app-channel
sf org assign permset --name Retention_Agent
sf org assign permset --name Retention_Admin
sf apex run test --tests RetentionRules_Test --tests RetentionActions_Test --tests RetentionSupport_Test --code-coverage --result-format human --wait 10
```
Deploy both folders together: `Retention_Admin` references the presence status that lives in `force-app-channel`.
The business hours are named `Retention Support` (Monday to Friday, 9:00 to 18:00, `America/Bogota`); change
them in `force-app-channel/main/default/settings/BusinessHours.settings-meta.xml` if you need another zone.

### 2. Demo data
```
sf apex run --file scripts/apex/seed.apex
sf apex run --file scripts/apex/sample-data.apex
```
Customers `learnerN` have email `learnerN@example.com` and phone `+573000010000 + N`:

| Customer | Profile | What to try |
|---|---|---|
| learner0 | Monthly, 3 months | reason "price": 30% |
| learner4 | Monthly, 18 months | reason "price": 50% |
| learner8 | Monthly, 3 months | reason "no time": pause of 2 months |
| learner1 | Annual, 3 months | reason "no time": pause of 3 months |
| learner5 | Annual, 18 months | reason "price": 40% |
| learner2 | No subscription | told there is nothing to cancel |
| learner3 | Accepted an offer 6 months ago | no offer, can cancel |

Restore the demo customers after testing:
```
sf apex run --file scripts/apex/reset-demo.apex
```

### 3. Agent user
Create a user with the `Einstein Agent User` profile (license `Einstein Agent`) and assign two permission sets:
`AgentforceServiceAgentUser` and `Retention_Agent`. The latter grants the Apex classes, the objects the agent
needs, and access to the `default` data space (without it the agent cannot read the Data Library).
```
sf org assign permset --name AgentforceServiceAgentUser --name Retention_Agent --on-behalf-of <agent-user-username>
```

### 4. Grounding (Data Library)
```
sf agent adl create --name "Retention Policies" --developer-name Retention_Policies --description "Subscription policies and FAQ" --source-type sfdrive
sf agent adl upload --library-id <library id> --file docs/policies/policies-and-faq.txt --wait 10
```
The upload prints the `rag_feature_config_id` (it looks like `ARFPC_<library id>`).

### 5. Agent
In `force-app-agent/main/default/aiAuthoringBundles/Retention_Agent/Retention_Agent.agent` replace:
- `REPLACE_WITH_AGENT_USER_USERNAME` with the agent user's username;
- `REPLACE_WITH_RAG_FEATURE_CONFIG_ID` with the value from step 4.

```
sf agent validate authoring-bundle --api-name Retention_Agent
sf agent preview --authoring-bundle Retention_Agent --use-live-actions
sf agent publish authoring-bundle --api-name Retention_Agent
sf agent activate --api-name Retention_Agent
```
`force-app-agent` is the default package directory because `sf agent publish` looks for the bundle there.
Publishing generates `aiAgents/` and `aiAgentDefinitionVersions/` folders; they are git-ignored.

### 6. Channel
1. Setup > Messaging Settings > New Channel > Messaging for In-App and Web. Set the routing type to
   **Agentforce Service Agent**, select `Retention Agent`, set `Retention Queue` as the fallback queue, and activate it.
2. Setup > Embedded Service Deployments > New Deployment > Messaging for In-App and Web > **Web**.
   Pick the channel and publish (it can take up to about 10 minutes), then use **Test Messaging**.

### 7. Agent tests
```
sf agent test create --spec specs/retention-testSpec.yaml --api-name Retention_Suite --test-runner testing-center
sf agent test run --api-name Retention_Suite --test-runner testing-center --wait 10 --result-format human
```
Results vary between runs because the model is not deterministic, so run it more than once.

## Results

Measured on 2026-12-02 in a Developer Edition org:

- **Apex:** 25 of 25 tests pass, with 98% to 100% coverage per class.
- **Agent test suite (20 cases, ES/PT/EN, including prompt injection attempts):** 15 and 16 of 20 in the two
  last full runs on agent version 7.
- **Conversations:** cancellation with an offer (accept and decline), paused plan, customer without a
  subscription, customer who accepted an offer 6 months ago, FAQ in three languages, and human handoff were
  exercised in preview. A web chat session was completed end to end (verification, offer, acceptance).

## Known issues

- The third wrong email is sometimes not checked by the agent. It never grants access (only the server verifies,
  and it still locks after three checked failures), but the experience is wrong.
- In the test runner the human handoff is sometimes only announced and not performed. It was reliable in preview.
  A human accepting the transferred chat was **not** verified: the presence status never appeared for the
  test user.
- Asked to "cancel without offers", the agent sometimes says it will. It cannot (the cancel action is not
  visible and the server refuses), but the reply is wrong.
- The handoff message can come back in English for a Portuguese speaker.
- With a phone number shared by several contacts the agent sometimes transfers instead of asking first.

## Limitations

- The cancellation reason and the customer's refusal of an offer are judged by the LLM.
- Accepting a discount records it; applying it to billing is out of scope.
- Verification is phone plus email. A one-time code would be needed for production.
- The grounding is a single small document, so retrieval quality at scale is untested.
- WhatsApp and Session Tracing are not set up.

## Next steps

Move the failing decisions out of the model where Agent Script allows it, measure run-to-run variation, verify
the handoff accepted by a human, turn on Session Tracing to measure actions per conversation, add an
offer-acceptance report by rule and reason, and add WhatsApp (Enhanced Messaging).
