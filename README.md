# Meridian National Bank — Fraud Case Escalation

## Business problem

Meridian National Bank needs a consistent way to collect fraud intake data, surface risk, protect customers, and route the most urgent cases to an investigation team. This Salesforce DX project adds a fraud-specific Case workflow, deterministic risk scoring, queue-based escalation, a related evidence register, and an investigator panel for the Case record page.

## Architecture

- **Case intake:** The `Fraud Investigation` record type uses its own Business Process and the `Fraud_Investigation` Case fields and validation rules.
- **Risk scoring:** `FraudCaseTrigger` delegates to `FraudCaseTriggerHandler`. Before-save logic sets a 20/45/70/90 score and Low/Medium/High/Critical risk level. Critical-risk cases are marked frozen.
- **Escalation:** New high- or critical-risk cases, and cases that are newly raised to those levels, move to the `High-Risk Escalation Queue`, receive the `Escalated - High Risk` status, and create a high-priority Task. The handler bulk-processes records and uses a static guard to avoid recursion.
- **Evidence:** `Fraud_Evidence__c` is a master-detail child of Case, with an auto-number name and a unique external transaction reference.
- **User experience:** `fraudInvestigationPanel` displays risk and freeze status, accepts evidence, and refreshes the related evidence table after creation.
- **Security:** `FraudCaseController` uses sharing enforcement and user-mode SOQL/DML. Permission sets provide investigator and intake access. Internal investigation notes are granted only to the investigator permission set.

## Data model

### Case

`Fraud_Investigation` has the categories Unauthorized Card Transaction, Wire Transfer Fraud, Phishing / Account Takeover, Identity Theft, and Check Fraud. It stores disputed amount, risk score, risk level, freeze status, and internal investigation notes. Intake requires a category and a positive disputed amount; closing requires notes.

Field history is enabled for Case and configured for Status, Owner, Disputed Amount, Risk Level, and Account Frozen.

### Fraud Evidence

`Fraud_Evidence__c` has name format `EV-{0000}`, is reportable, supports activities and history, and is controlled by its Case parent. It records Evidence Type, Transaction Reference ID, Transaction Amount, and Evidence Details. The transaction reference is both unique and an External ID.

## Security model

- **Fraud Desk Investigator:** Read/Create/Edit on Case, including risk score and internal notes; full CRUD on Fraud Evidence.
- **Branch Intake Agent:** Read/Create on Case and Fraud Evidence; no field permission is granted for Internal Investigation Notes.

Salesforce permission sets only grant access; they cannot revoke access granted by a user's profile or another permission set. To ensure branch users cannot read or edit internal notes, assign them a profile with no access to that field and do not assign them the investigator permission set.

The trigger performs its routing and task work in Apex trigger context. The Aura-enabled controller is `with sharing` and uses `WITH USER_MODE` queries and user-mode insert so component reads and writes honor the running user's record, object, and field permissions.

## Project layout

```text
force-app/main/default/
  classes/                 Apex controller, handler, and tests
  lwc/fraudInvestigationPanel/
  objects/                 Case and Fraud_Evidence__c metadata
  permissionsets/
  queues/
  standardValueSets/
  triggers/
manifest/package.xml
sfdx-project.json
```

## Deployment

Requirements: Salesforce CLI (`sf`) and an authenticated Developer Edition org.

1. Authenticate and choose an org alias:

   ```sh
   sf org login web --alias meridian-dev --instance-url https://login.salesforce.com
   ```

2. Deploy the manifest and run all local tests:

   ```sh
   sf project deploy start --manifest manifest/package.xml --target-org meridian-dev --test-level RunLocalTests
   ```

3. Assign `Fraud_Desk_Investigator` or `Branch_Intake_Agent` to users from Setup, and add the `fraudInvestigationPanel` component to a Case Lightning Record Page.

4. Confirm the Case status values, record type, queue membership, permission assignments, and Lightning page activation in the target org.

The queue is created without static members so the bank can select its appropriate investigator group after deployment. Add users or public groups to the queue in Setup before routing cases in production.

## Demo walkthrough

1. Create a Case using the **Fraud Investigation** record type. Choose a fraud category and enter a positive disputed amount.
2. Enter an amount below $500 to see Low / 20; use $500 or more for Medium / 45; use $1,500 or phishing/account takeover for High / 70; use $5,000 or wire transfer fraud for Critical / 90 and frozen.
3. Save a High or Critical Case. Confirm it is owned by High-Risk Escalation Queue, has status Escalated - High Risk, and has an urgent high-priority Task.
4. Open the Fraud Investigation Panel on the Case page, add transaction or other evidence, and verify it appears in the evidence table.
5. Add investigation notes before selecting either closed resolution status.

## Validation and org access notes

The source targets API 61.0 and was deployed to the authenticated `MeridianFraudOrg` Developer Edition org. The metadata deployment and Apex deployment both succeeded. All 8 Apex tests passed; the reported org-wide coverage was 99%, with 100% coverage for `FraudCaseController`, `FraudCaseRiskDetails`, and `FraudCaseTrigger`, and 98% for `FraudCaseTriggerHandler`.

The permission sets grant access to `FraudCaseController`. Because the controller class is introduced in the second deployment phase, deploy the permission sets initially without their `<classAccesses>` entries; include the entries in the second phase with the Apex classes, as done for this deployment.

Source repository: https://github.com/VunnamLakshmipravallika/Meridian-National-Bank
