# Meridian National Bank — Fraud Case Escalation

## Business problem

Meridian National Bank needs a consistent way to collect fraud intake data, surface risk, protect customers, and route the most urgent cases to an investigation team. This Salesforce DX project adds a fraud-specific Case workflow, deterministic risk scoring, queue-based escalation, a related evidence register, and an investigator panel for the Case record page.

## Architecture

- **Case intake:** The `Fraud Investigation` record type uses its own Business Process and the `Fraud_Investigation` Case fields and validation rules.
- **Risk scoring:** `FraudCaseTrigger` delegates to `FraudCaseTriggerHandler`. Before-save logic sets a 20/45/70/90 score and Low/Medium/High/Critical risk level. Critical-risk cases are marked frozen.
- **Flow automation:** The active before-save `Fraud_Case_High_Risk_Escalation` record-triggered Flow runs on Case create and update when `Risk_Level__c` is High. It sets Priority to High and Owner to the `Fraud Investigation Queue`.
- **Apex escalation:** Newly high- or critical-risk cases are also escalated by Apex, which sets status to `Escalated - High Risk` and creates a high-priority Task. The handler bulk-processes records and uses a static guard to avoid recursion. Both the Flow and handler route to the same queue.
- **Record sharing:** A criteria-based Case sharing rule grants Read/Write access to the Fraud Investigation Team public group for High-risk cases.
- **Evidence:** `Fraud_Evidence__c` is a master-detail child of Case, with an auto-number name and a unique external transaction reference.
- **User experience:** `fraudInvestigationPanel` displays risk and freeze status, accepts evidence, and refreshes the related evidence table after creation.
- **Security:** `FraudCaseController` uses sharing enforcement and user-mode SOQL/DML. Permission sets provide investigator and intake access, while the Case sharing rule extends record access to the investigation team. Internal investigation notes are granted only to the investigator permission set.

## Data model

### Case

`Fraud_Investigation` has the categories Unauthorized Card Transaction, Wire Transfer Fraud, Phishing / Account Takeover, Identity Theft, and Check Fraud. It stores disputed amount, risk score, risk level, freeze status, and internal investigation notes. Intake requires a category and a positive disputed amount; closing requires notes.

Field history is enabled for Case and configured for Status, Owner, Disputed Amount, Risk Level, and Account Frozen.

### Fraud Evidence

`Fraud_Evidence__c` has name format `EV-{0000}`, is reportable, supports activities and history, and is controlled by its Case parent. It records Evidence Type, Transaction Reference ID, Transaction Amount, and Evidence Details. The transaction reference is both unique and an External ID.

## Security model

- **Branch Intake Agent (intake tier):** Read/Create on Case and Fraud Evidence. This permission set grants no access to Internal Investigation Notes; the assigned profile and other permission sets must also avoid granting that field.
- **Fraud Desk Investigator (investigation tier):** Read/Create/Edit on Case, including risk score and internal notes; full CRUD on Fraud Evidence.
- **Fraud Investigation Team (record-sharing tier):** Criteria-based Read/Write Case access for High-risk records, independent of the object/field permissions supplied by a user's profile and permission sets.

Salesforce permission sets only grant access; they cannot revoke access granted by a user's profile or another permission set. To ensure branch users cannot read or edit internal notes, assign them a profile with no access to that field and do not assign them the investigator permission set.

The trigger performs its routing and task work in Apex trigger context. The Aura-enabled controller is `with sharing` and uses `WITH USER_MODE` queries and user-mode insert so component reads and writes honor the running user's record, object, and field permissions. Queue and public-group membership must be maintained in Setup.

## Reporting & Analytics

The `Fraud Cases by Risk Level` report is saved in the public unfiled folder. It is a Case summary report grouped by Risk Level with a horizontal bar chart counting cases. Its detail columns include Owner, Account, Subject, Created Date, Age, Open, and Closed, supporting triage review and risk distribution.

The **Meridian Fraud Operations Dashboard** exists in `MeridianOrg` (DeveloperName `MTAwKqSWipqFNqcWRGlEBkrRDuUIFH`) in the owner's **My Personal Dashboards** folder. Its single component is a donut chart titled **Fraud Cases by Risk Level**, based on the `Fraud Cases by Risk Level` report, grouped by `Case.Risk_Level__c`, and counting Cases (`RowCount`). It shows the total and is configured for up to six risk-level groups. At retrieval time the component reported `NO_DATA`.

Salesforce Metadata API doesn't expose this private dashboard for source retrieval: `sf org list metadata --metadata-type Dashboard` lists no private components, and a direct retrieve reports that the Dashboard cannot be found. Its XML is therefore not included in this project. Move or copy it to a shared Dashboard folder and retrieve it from there to add it to source control.

The `Fraud Cases by Risk Level` report is available as a dashboard source. Recommended Executive Dashboard components are open Cases by Risk Level, Cases by Status and Owner, disputed amount by Fraud Category, frozen accounts requiring follow-up, and evidence volume by Evidence Type. Share the dashboard with the Fraud Investigation Team after moving it to a shared folder.

## Project layout

```text
force-app/main/default/
  classes/                 Apex controller, handler, and tests
  flows/                   High-risk record-triggered flow
  groups/                  Fraud investigation team
  lwc/fraudInvestigationPanel/
  objects/                 Case and Fraud_Evidence__c metadata
  permissionsets/
  queues/
  reports/                 Fraud risk report and retrieved Flow reports
  sharingRules/            Case high-risk team access rule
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

3. Assign `Fraud_Desk_Investigator` or `Branch_Intake_Agent` to users from Setup; add investigators to the Fraud Investigation Team group; and add the `fraudInvestigationPanel` component to a Case Lightning Record Page.

4. Confirm the Case status values, record type, queue membership, permission assignments, and Lightning page activation in the target org.

Both queues are created without static members so the bank can select its appropriate investigator group after deployment. Add investigators to the Fraud Investigation Queue and the Fraud Investigation Team public group in Setup before routing or sharing cases in production.

## Demo walkthrough

1. Create a Case using the **Fraud Investigation** record type. Choose a fraud category and enter a positive disputed amount.
2. Enter an amount below $500 to see Low / 20; use $500 or more for Medium / 45; use $1,500 or phishing/account takeover for High / 70; use $5,000 or wire transfer fraud for Critical / 90 and frozen.
3. Save a High or Critical Case. Confirm it is owned by High-Risk Escalation Queue, has status Escalated - High Risk, and has an urgent high-priority Task.
4. Open the Fraud Investigation Panel on the Case page, add transaction or other evidence, and verify it appears in the evidence table.
5. Add investigation notes before selecting either closed resolution status.

## Validation and org access notes

The source targets API 61.0 and was deployed to the authenticated `MeridianOrg` Developer Edition org. All 8 Apex tests passed in the full test run, reporting 99% org-wide coverage. After the Flow and queue alignment, all 6 fraud-specific tests passed; `FraudCaseController`, `FraudCaseRiskDetails`, and `FraudCaseTrigger` were at 100%, and `FraudCaseTriggerHandler` was at 98%.

The permission sets grant access to `FraudCaseController`. Because the controller class is introduced in the second deployment phase, deploy the permission sets initially without their `<classAccesses>` entries; include the entries in the second phase with the Apex classes, as done for this deployment.

Source repository: https://github.com/VunnamLakshmipravallika/Meridian-National-Bank
