# 🔄 IAM JML Lifecycle

![PowerShell](https://img.shields.io/badge/PowerShell-5391FE?style=for-the-badge&logo=powershell&logoColor=white)
[![Tests](https://img.shields.io/github/actions/workflow/status/Anne-LaureS/IAM-JML-Lifecycle/tests.yml?branch=main&style=for-the-badge&label=Tests%205.1%20%C2%B7%207&logo=githubactions&logoColor=white)](https://github.com/Anne-LaureS/IAM-JML-Lifecycle/actions/workflows/tests.yml)
![ActiveDirectory](https://img.shields.io/badge/Active%20Directory-0078D4?style=for-the-badge&logo=windows&logoColor=white)
![Okta](https://img.shields.io/badge/Okta-007DC1?style=for-the-badge&logo=okta&logoColor=white)
![IAM](https://img.shields.io/badge/IAM-Identity%20Lifecycle-0d1117?style=for-the-badge)
[![Licence MIT](https://img.shields.io/badge/Licence-MIT-0d1117?style=for-the-badge)](LICENSE)

Automatisation Joiner/Mover/Leaver (JML) sur Active Directory — la brique qui referme le cycle
de vie identité que [LDAP-App-Role-Audit](https://github.com/Anne-LaureS/LDAP-App-Role-Audit)
et [IAM-Access-Recertification](https://github.com/Anne-LaureS/IAM-Access-Recertification)
laissent ouverte : ces deux repos détectent et décident quoi révoquer, celui-ci exécute
réellement la création, la modification et la désactivation des comptes dans l'annuaire.

Testé contre le même lab Active Directory (Windows Server 2022, `DC1.society.local`) que
LDAP-App-Role-Audit.

Gère l'appartenance aux groupes standard d'un compte sur la durée de son cycle de vie ; pour une
appartenance **temporaire** à un groupe à privilège (accès juste-à-temps), voir
[IAM-JIT-PAM](https://github.com/Anne-LaureS/IAM-JIT-PAM).

## 🗺️ En un coup d'œil

Le risque traité (en rouge), ce que fait le dépôt, ce qu'il apporte. Une couleur par dépôt, la même dans tout le portfolio.

```mermaid
%%{init: {"flowchart":{"wrappingWidth":220}}}%%
flowchart LR
  R["❓ Arrivées, mobilités, départs<br/>traités à la main : accès en trop,<br/>comptes de partis encore actifs"]:::risk
  RH["Export RH<br/>CSV périodique"]:::jml
  B["Invoke-JMLBatch<br/>une action par ligne"]:::jml
  J["Joiner<br/>compte + accès de base<br/>du département"]:::jml
  M["Mover<br/>accès de l'ancien poste retirés,<br/>non justifiés signalés"]:::jml
  L["Leaver<br/>tout retiré, compte désactivé,<br/>preuve horodatée"]:::jml
  AD[("Active Directory<br/>+ 🔑 Okta, même cycle synchronisé")]:::ad
  GOV["🧭 Dashboard<br/>départs traités sous 24 h"]:::gov
  V["✅ Aucun accès ne survit<br/>à un départ ou à une mobilité,<br/>et on peut le prouver"]:::value
  R --> RH --> B
  B --> J & M & L
  J & M & L --> AD
  L --> GOV
  AD --> V
  classDef risk fill:#fee2e2,stroke:#dc2626,stroke-width:2px,color:#7f1d1d
  classDef value fill:#ffffff,stroke:#1f2328,stroke-width:2px,color:#1f2328
  classDef ad fill:#ffffff,stroke:#8c959f,stroke-dasharray:4 3,color:#1f2328
  classDef aud fill:#ccfbf1,stroke:#0d9488,stroke-width:2px,color:#1f2328
  classDef rec fill:#dcfce7,stroke:#16a34a,stroke-width:2px,color:#1f2328
  classDef jml fill:#fef9c3,stroke:#ca8a04,stroke-width:2px,color:#1f2328
  classDef pam fill:#ffedd5,stroke:#ea580c,stroke-width:2px,color:#1f2328
  classDef okta fill:#dbeafe,stroke:#2563eb,stroke-width:2px,color:#1f2328
  classDef bind fill:#fce7f3,stroke:#db2777,stroke-width:2px,color:#1f2328
  classDef k8s fill:#ede9fe,stroke:#7c3aed,stroke-width:2px,color:#1f2328
  classDef gov fill:#e2e8f0,stroke:#475569,stroke-width:2px,color:#1f2328
```

## 🗂️ Structure du repo

```text
IAM-JML-Lifecycle/
├── .github/                           # CI GitHub Actions (tests 5.1 et 7) (1 fichier)
├── okta/                              # V2 : synchronisation Okta (clé de service, sans jeton super admin)
│   ├── iam-jml-provisioning.jwk.json  # clé publique de l'application
│   ├── New-OktaServiceKey.ps1         # crée la clé de l'application de service
│   ├── okta-service-app.json          # description de l'application de service
│   └── OktaAuth.psm1                  # authentification OAuth par assertion signée
├── sample-data/                       # flux RH d'exemple et données du lab (15 fichiers)
├── screenshots/                       # captures des scénarios (23 fichiers)
├── tests/                             # tests Pester
│   ├── Lifecycle.Tests.ps1            # cycle de vie Joiner, Mover, Leaver
│   ├── OktaAuth.Tests.ps1             # authentification Okta
│   ├── Quality.Tests.ps1              # analyse statique de tous les scripts (PSScriptAnalyzer)
│   ├── Regression.Tests.ps1           # résultats publiés rejoués
│   └── TestHelpers.ps1                # doublures communes aux tests
├── .gitignore                         # fichiers exclus du dépôt
├── department-group-mapping.json      # service RH vers groupes AD
├── Disable-Leaver.ps1                 # Leaver : désactive le compte et consigne la preuve
├── Expand-LabApplications.ps1         # enrichit le lab AD (univers bancaire : applications, groupes, partages)
├── Get-ProvisioningCatalog.ps1        # génère le catalogue de provisioning par service
├── Invoke-JMLBatch.ps1                # traite un lot RH (Joiner, Mover, Leaver)
├── JML_Run_Report_Delai.csv           # rapport du délai entre départ RH et désactivation
├── JML_Run_Report.csv                 # rapport du dernier lot
├── LICENSE                            # Licence MIT
├── New-Joiner.ps1                     # Joiner : crée le compte et ses accès de base
├── Provisioning_Catalog.csv           # catalogue de provisioning
├── PSScriptAnalyzerSettings.psd1      # réglages de l'analyse statique
├── README.md                          # ce document
├── Set-DeviceStatus.ps1               # active ou désactive l'objet ordinateur AD selon l'état du poste
├── Sync-OktaJoiner.ps1                # V2 : crée l'utilisateur dans Okta
├── Sync-OktaLeaver.ps1                # V2 : désactive l'utilisateur dans Okta
├── Sync-OktaMover.ps1                 # V2 : met à jour l'utilisateur dans Okta
└── Update-Mover.ps1                   # Mover : change les accès, avec revue des cumuls
```

## ⚙️ Les scripts

| # | Script | Rôle | Sortie |
|---|---|---|---|
| — | [`New-Joiner.ps1`](New-Joiner.ps1) | Crée un compte et lui attribue son accès de base selon son département | Objet résultat (SamAccountName, mot de passe temporaire, groupes assignés) |
| — | [`Update-Mover.ps1`](Update-Mover.ps1) | Retire les groupes de l'ancien département, ajoute ceux du nouveau, et signale (ou retire) les accès qui ne sont plus justifiés | Objet résultat (groupes retirés/ajoutés, accès non justifiés) |
| — | [`Disable-Leaver.ps1`](Disable-Leaver.ps1) | Retire tous les accès, désactive le compte, le déplace dans OU=Leavers, et en garde la preuve (heure, auteur, motif, délai) | Objet résultat + ligne dans `Leaver_Evidence.csv` |
| — | [`Set-DeviceStatus.ps1`](Set-DeviceStatus.ps1) | Active/désactive un objet ordinateur AD (perdu/retrouvé/non rendu) | Objet résultat (action, statut) |
| — | [`Invoke-JMLBatch.ps1`](Invoke-JMLBatch.ps1) | Orchestrateur : lit un CSV RH et dispatche chaque ligne vers le script adapté | `JML_Run_Report_AAAA-MM-JJ.csv` |
| — | [`Get-ProvisioningCatalog.ps1`](Get-ProvisioningCatalog.ps1) | Recense, par application, comment les accès sont attribués et retirés, et la priorité de convergence | `Provisioning_Catalog.csv` |
| — | [`Expand-LabApplications.ps1`](Expand-LabApplications.ps1) | Enrichit le lab AD : applications/rôles, comptes admin/service/dormants, groupes AGDLP, partages (voir la section dédiée) | Rapport `Expand-LabApplications_Report_AAAA-MM-JJ.csv` |

Les 4 premiers scripts sont indépendants et directement utilisables un par un (paramètres
explicites, pas besoin de passer par l'orchestrateur pour traiter un seul cas). L'orchestrateur
sert à traiter un lot — le cas réel d'un export RH périodique.

## ⚙️ Pipeline

```
Export RH (CSV) --> Invoke-JMLBatch.ps1 --dispatch par ActionType-->
    Joiner      --> New-Joiner.ps1       --> compte créé + accès de base
    Mover       --> Update-Mover.ps1     --> accès mis à jour + accès non justifiés signalés
    Leaver      --> Disable-Leaver.ps1   --> compte désactivé, accès retiré, preuve horodatée
                        │
                        └──► si matériel non rendu ──► Set-DeviceStatus.ps1 (NonRendu)
    DeviceLost  --> Set-DeviceStatus.ps1 (Perdu)
    DeviceFound --> Set-DeviceStatus.ps1 (Retrouve)
                                    │
                                    ▼
                        JML_Run_Report_AAAA-MM-JJ.csv
```

## ▶️ Utilisation

Les commandes ci-dessous s'exécutent depuis la racine du repo et sont directement à
copier-coller (adapter les valeurs FirstName/LastName/Department à votre cas).

### 👤 Un cas isolé

```powershell
.\New-Joiner.ps1 -FirstName "Alice" -LastName "Fontaine" -Department "CRM"
```

```powershell
.\Update-Mover.ps1 -SamAccountName "afontaine" -OldDepartment "CRM" -NewDepartment "ERP"
```

```powershell
.\Disable-Leaver.ps1 -SamAccountName "kbenatia" -AssetTag "LAPTOP-KBENATIA" -EquipmentReturned:$false
```

```powershell
.\Set-DeviceStatus.ps1 -AssetTag "LAPTOP-AFONTAINE" -Reason Perdu
```

Chaque script demande les identifiants du bind AD interactivement (`Get-Credential`) s'ils ne
sont pas fournis via `-Credential`, et supporte `-WhatIf` pour simuler sans rien écrire dans
l'annuaire.

### 📦 Un lot (export RH)

```powershell
.\Invoke-JMLBatch.ps1 -HRFeedCsv .\sample-data\HR_Feed_Sample.csv -OutputReportCsv .\JML_Run_Report.csv
```

Demande les identifiants **une seule fois** pour tout le lot, puis dispatche chaque ligne du
CSV vers le script correspondant selon la colonne `ActionType` (`Joiner`, `Mover`, `Leaver`,
`DeviceLost`, `DeviceFound`) — voir [`sample-data/HR_Feed_Sample.csv`](sample-data/HR_Feed_Sample.csv)
pour le schéma complet des colonnes. Une ligne en échec n'interrompt pas le traitement des
suivantes.

Par défaut, `-OutputReportCsv` est nommé avec la date du jour
(`JML_Run_Report_AAAA-MM-JJ.csv`) — utile en usage réel (une trace par exécution), mais la
commande ci-dessus fixe volontairement un nom constant pour que l'exemple reste copiable sans
changer de date.

## 📊 Exemple de bout en bout

Avec les données d'exemple ([`sample-data/HR_Feed_Sample.csv`](sample-data/HR_Feed_Sample.csv)
— 2 Joiners, 1 Mover, 1 Leaver avec matériel non rendu, 1 cycle perdu/retrouvé), résultat réel
obtenu contre le lab AD (`DC1.society.local`) en exécutant la commande ci-dessus :

| Ligne | Résultat |
|---|---|
| Joiner Alice Fontaine (CRM) | Compte `afontaine` créé, groupe `CRM-Lecture` assigné |
| Joiner Karim Benatia (RH) | Compte `kbenatia` créé, groupe `RH-Standard` assigné |
| Mover `afontaine` (CRM → ERP) | `CRM-Lecture` retiré, `ERP-Utilisateur` ajouté |
| DeviceLost `LAPTOP-AFONTAINE` | Objet ordinateur désactivé |
| DeviceFound `LAPTOP-AFONTAINE` | Objet ordinateur réactivé |
| Leaver `kbenatia` (matériel non rendu) | Groupe `RH-Standard` retiré, compte désactivé et déplacé vers `OU=Leavers`, `LAPTOP-KBENATIA` désactivé |

**6 lignes traitées, 6 succès, 0 échec** — [`JML_Run_Report.csv`](JML_Run_Report.csv) (mot de
passe temporaire retiré du fichier avant publication).

![Identifiants demandés une seule fois pour tout le lot](screenshots/credential-prompt.png)

![Exécution des 6 lignes du batch en console](screenshots/terminal-run.png)

### 🧭 Mapping département → accès

[`department-group-mapping.json`](department-group-mapping.json) associe chaque département à
son (ses) groupe(s) AD de base — repris tels quels des groupes déjà audités par
LDAP-App-Role-Audit et recertifiés par IAM-Access-Recertification, pour que le compte créé ici
ait exactement l'accès que les deux autres repos savent auditer et recertifier ensuite.
Volontairement limité aux rôles "Standard"/"Lecture" — l'élévation vers un rôle Admin se
demande séparément, le birthright reste du moindre privilège.

## 🧪 Robustesse — cas limites testés

Au-delà du scénario nominal ci-dessus, ces comportements sont vérifiés contre le lab réel :

**CSV RH introuvable** — message d'erreur clair, arrêt immédiat, aucun prompt d'identifiants inutile :

![Test CSV introuvable](screenshots/test-csv-introuvable.png)

**`ActionType` inconnu dans une ligne** — signalée en échec sans interrompre le reste du batch
(voir [`sample-data/HR_Feed_BadActionType_Test.csv`](sample-data/HR_Feed_BadActionType_Test.csv)) :

![Test ActionType inconnu](screenshots/test-actiontype-inconnu.png)

**Département absent de `department-group-mapping.json`** — warning explicite, compte créé
quand même, aucun groupe assigné (pas d'échec silencieux) :

![Test département absent du mapping](screenshots/test-departement-absent.png)

**Leaver sans matériel à traiter** (`-AssetTag` omis) — désactivation/déplacement normaux,
aucune tentative sur un objet ordinateur :

![Test leaver sans matériel](screenshots/test-leaver-sans-materiel.png)

**`-WhatIf` isolé sur un compte réel existant** — toutes les actions AD affichées en
simulation, rien modifié pour de vrai :

![Test WhatIf isolé](screenshots/test-whatif-isole.png)

## 🔍 Mover sans cumul silencieux, Leaver avec preuve

**Mover : revue des accès non justifiés.** Le mapping ne retire que les groupes de l'ancien
département. Un accès obtenu autrement (un rôle de validation, un droit demandé à part) survit au
mouvement et s'ajoute aux nouveaux droits, sans que personne ne le voie : c'est ainsi que se créent
les cumuls de privilèges au fil des mobilités. `Update-Mover.ps1` liste donc, après le mouvement, les
groupes applicatifs (`-ReviewScope`, par défaut ceux de `OU=Applications`) que le compte détiendra
encore et qui ne sont pas prévus pour le nouveau département :

- par défaut, ils sont **signalés** (`UnjustifiedAction = À revoir`) : ils ont pu être demandés
  légitimement, et la décision revient au manager ou à la campagne de recertification ;
- avec `-RemoveUnjustified` (ou `-RemoveUnjustifiedOnMover` sur l'orchestrateur), ils sont **retirés**.

**Leaver : preuve horodatée.** `Disable-Leaver.ps1` enregistre l'heure exacte de la désactivation
(`DisabledAt`), le compte qui l'a faite (`PerformedBy`) et le motif (`-Reason` : fin de contrat, rupture
anticipée, disciplinaire, autre). Si la date de l'évènement RH est fournie (`-EventDate`), le délai est
mesuré (`DelayHours`) et comparé à la cible (`-SlaHours`, **24 h** par défaut). Hors simulation, chaque
départ ajoute une ligne au registre `Leaver_Evidence.csv` (non publié : trace d'exécution) et la
description AD du compte reprend date, heure, auteur et motif. Dans un export RH, les colonnes
facultatives `Reason` et `EventDate` sont transmises par `Invoke-JMLBatch.ps1`.

Test en simulation sur deux comptes du lab :

```powershell
.\Update-Mover.ps1 -SamAccountName dfabre -OldDepartment Paiements -NewDepartment Tresorerie -WhatIf
.\Disable-Leaver.ps1 -SamAccountName nperrin -Reason 'Rupture anticipée' -EventDate '2026-11-27 09:00' -WhatIf
```

![Mover avec revue des accès, Leaver avec preuve, en simulation](screenshots/mover-revue-leaver-preuve.png)

- **Mover `dfabre` (Paiements → Trésorerie)** : le mapping retire `Paiements-Initiateur` et
  `CoreBanking-Consultation` et ajoute `Tresorerie-FrontOffice`, mais `Paiements-Validateur` resterait en
  place. La revue le signale « À revoir » : sans elle, dfabre arriverait en trésorerie en gardant le
  droit de valider des paiements.

**Du signalement à la décision.** Dans le rapport du batch, `Invoke-JMLBatch.ps1` écrit pour chaque
mover des colonnes structurées : `OldDepartment`, `NewDepartment`, `UnjustifiedGroups`,
`UnjustifiedAction` et `EventDate`. La micro-certification d'IAM-Access-Recertification
([`New-MoverMicroCertification.ps1`](https://github.com/Anne-LaureS/IAM-Access-Recertification/blob/main/New-MoverMicroCertification.ps1))
les lit pour faire décider chaque accès « À revoir » par le propriétaire de l'application, sous 5
jours, sans attendre la prochaine campagne. `-Credential` permet de lancer le batch sans saisie
(exécution planifiée).

```powershell
.\Invoke-JMLBatch.ps1 -HRFeedCsv .\sample-data\HR_Feed_Mover_Revue.csv -OutputReportCsv .\sample-data\JML_Run_Report_Mover_Revue.csv -WhatIf
```

Sur le lab, en simulation ([`HR_Feed_Mover_Revue.csv`](sample-data/HR_Feed_Mover_Revue.csv) →
[`JML_Run_Report_Mover_Revue.csv`](sample-data/JML_Run_Report_Mover_Revue.csv)) : `mchevalier` (Crédit
vers Risques) garderait `Credit-Decisionnaire`, `jmasson` (Agences vers Back-Office) garderait
`KYC-Validateur`. Les deux sont signalés « À revoir », puis mis en micro-certification.
- **Leaver `nperrin`** : motif « Rupture anticipée », évènement RH le 27/11 à 09:00, désactivation simulée
  le 28/11 à 20:06 par `SOCIETY\Administrateur`, soit **35,1 h** : `SlaRespected = Non`, le dépassement de
  la cible de 24 h est bien détecté. En simulation, aucun registre n'est écrit.

**Départs réels mesurés contre la cible de 24 h.** Pour alimenter l'indicateur de délai, deux départs ont
été traités pour de vrai dans le lab, sur deux comptes de test créés par le même lot
([`sample-data/HR_Feed_Leaver_Delai.csv`](sample-data/HR_Feed_Leaver_Delai.csv)) :

```powershell
.\Invoke-JMLBatch.ps1 -HRFeedCsv .\sample-data\HR_Feed_Leaver_Delai.csv -OutputReportCsv .\JML_Run_Report_Delai.csv
```

![Deux départs traités, preuve et délai mesurés (mots de passe temporaires masqués)](screenshots/leaver-delai-preuve.png)

| Compte | Motif | Évènement RH | Désactivé le | Délai | Cible 24 h |
|---|---|---|---|---|---|
| `tdelaiok` | Fin de contrat | 28/11 18:00 | 28/11 20:47 | 2,8 h | respectée |
| `tdelaiko` | Rupture anticipée | 26/11 09:00 | 28/11 20:47 | 59,8 h | dépassée |

Les dates d'évènement RH sont fixées dans l'export de test pour produire les deux cas ; la
désactivation, elle, est réelle. Le registre produit est publié comme exemple :
[`sample-data/Leaver_Evidence.csv`](sample-data/Leaver_Evidence.csv) (le registre de travail, à la
racine, reste exclu de git). Il alimente l'indicateur « Départs traités sous 24 h » du
[dashboard](https://anne-laures.github.io/IAM-Governance-Roadmap/kpi.html). Rapport du lot :
[`JML_Run_Report_Delai.csv`](JML_Run_Report_Delai.csv), sans mot de passe temporaire.

## 🗂️ Catalogue de provisioning

Pour chaque application : comment un accès est-il attribué, comment est-il retiré, et faut-il le faire
évoluer ? [`Get-ProvisioningCatalog.ps1`](Get-ProvisioningCatalog.ps1) ne demande aucune déclaration :
il déduit la réponse de l'audit des rôles et de [`department-group-mapping.json`](department-group-mapping.json),
c'est-à-dire de ce que le cycle JML fait réellement. Sans accès à l'annuaire, sous Windows PowerShell
5.1 ou PowerShell 7.

```powershell
.\Get-ProvisioningCatalog.ps1
```

| Question | Règle |
|---|---|
| Attribution | Un rôle du mapping est attribué **automatiquement** à l'arrivée et recalculé au mouvement ; tout autre rôle est attribué **manuellement**, sur demande. L'application est Automatique, Mixte ou Manuelle selon ses attributions réelles. |
| Retrait au départ | Automatique pour toute application gérée par des groupes de l'annuaire : `Disable-Leaver.ps1` retire tous les groupes. |
| Retrait au mouvement | Automatique pour les rôles du mapping ; les autres sont signalés « à revoir » par `Update-Mover.ps1`. |
| Priorité de convergence | **Haute** : application Très élevé majoritairement manuelle. **Moyenne** : autre application Très élevé, ou Élevé majoritairement manuelle. **Basse** : le reste. La criticité vient d'[IAM-Access-Recertification](https://github.com/Anne-LaureS/IAM-Access-Recertification). |

Sur le lab ([`Provisioning_Catalog.csv`](Provisioning_Catalog.csv)) : **22 applications recensées sur 22**,
**56 % des attributions automatiques** (52 sur 93). Photo du 20/12/2026, après la campagne 2 : les accès révoqués à la clôture (19/12) ont quitté l'annuaire, d'où 93 attributions au lieu de 176 (67 % automatiques avant la campagne, photo du 28/11). Les accès retirés étaient surtout des attributions automatiques : la part manuelle ressort mécaniquement plus forte.

| Constat | Applications |
|---|---|
| Entièrement manuelle | `HealthSide` (4), `IAM-Portail` (4), `KYC-LCBFT` (1), `Monetique` (2) : aucun rôle attribué par le mapping, chaque accès est demandé un à un |
| Majoritairement manuelle | `ITSM` (33 % automatique), `Credit`, `Paiements-SEPA` et `Tresorerie-Marches` (50 %) |
| Priorité moyenne de convergence | `CoreBanking`, `ERP`, `IAM-Portail`, `ITSM` |
| Priorité haute | `Credit`, `KYC-LCBFT`, `Monetique`, `Paiements-SEPA`, `Tresorerie-Marches` : applications Très élevé majoritairement manuelles |
| Criticité à établir | `HealthSide` : classée Basse par défaut tant que sa criticité (Très élevé attendu : données de santé) n'est pas dans `app-criticality.json` ; à faire à la campagne de janvier |

Le retrait au départ est automatique partout ; c'est le retrait au **mouvement** qui dépend de la revue
pour les rôles manuels. Les rôles d'administration et d'approbation ne sont jamais dans le mapping : ils
restent manuels par construction, et c'est voulu (moindre privilège).

## 🏦 Enrichissement du lab AD (univers bancaire)

Le lab initial (21 comptes, 8 applications) a permis de valider chaque outil séparément. Pour les
éprouver ensemble sur des cas réalistes, l'annuaire a été enrichi pour couvrir une activité IAM
complète. Plutôt que de créer un annuaire à côté, l'existant a été **étendu** : mêmes OU
(`OU=Applications`, `OU=Utilisateurs`), même schéma application → rôles → membres, même
pipeline JML pour créer les personnes. Le script
[`Expand-LabApplications.ps1`](Expand-LabApplications.ps1) ajoute ce que le cycle JML ne crée pas
(applications, rôles, comptes privilégiés, groupes, partages), à partir de fichiers de données
`sample-data\Lab_*.csv`. Il est **rejouable** : ce qui existe est constaté (`Exists`), seul ce qui
manque est créé, rien n'est supprimé ni écrasé.

### 📌 Prérequis

- Module **ActiveDirectory** (RSAT) sur le poste qui lance le script, et un compte administrateur
  saisi **avec le préfixe du domaine** (`SOCIETY\Administrateur`). Les identifiants sont vérifiés
  au démarrage : si vides ou refusés, le script s'arrête tout de suite au lieu de produire une
  erreur par ligne.
- **WinRM, uniquement pour `-Step Shares`.** La création des dossiers partagés s'exécute sur le
  serveur via `Invoke-Command`. Depuis un poste **non membre du domaine**, WinRM refuse la
  connexion tant que le serveur n'est pas dans la liste `TrustedHosts` du client (PowerShell en
  administrateur) :

  ```powershell
  Set-Item WSMan:\localhost\Client\TrustedHosts -Value "DC1.society.local" -Concatenate -Force
  ```

  Acceptable sur un lab isolé ; en production, préférer un poste joint au domaine (Kerberos) ou
  WinRM en HTTPS. `TrustedHosts` désactive l'authentification du serveur pour cet hôte.
- **Windows en français** : les comptes intégrés (`Administrateurs`, `Admins du domaine`) sont
  désignés par leur **SID** et non par leur nom, sinon la résolution des comptes échoue
  (`Le mappage entre les noms de compte et les ID de sécurité n'a pas été effectué`).

### 🧩 Ce qui a été ajouté (relevé sur le lab)

| Élément | Volume | Source |
|---|---|---|
| Applications (OU) et rôles (groupes) | 13 nouvelles OU, 46 groupes-rôles → **21 applications** à ce stade, puis 22 avec HealthSide ajoutée le 20/12/2026 (dont `IAM-Portail` et 2 rôles `ERP`/`ITSM` ajoutés pour les archétypes SoD, voir plus bas) | `Lab_Applications.csv` |
| Utilisateurs « métier » | **55 joiners** dans 15 nouveaux départements (Agences, Crédit, Conformité, Paiements, Trésorerie, Back-Office, Risques, Monétique, Audit interne, Direction, IT, Sécurité, Helpdesk, Développeurs, Achats) | `HR_Feed_Banque.csv` + `department-group-mapping.json` |
| Comptes spéciaux | 7 comptes admin (`adm-*`, dans `OU=Admins`), 4 comptes de service (`svc-*`), 6 comptes dormants/orphelins | `Lab_Accounts.csv` |
| Groupes AGDLP | 15 groupes `G-<Département>`, 7 profils `G-ROLE-*` (admins), 12 groupes domaine local `R-SHARE-*` | `Lab_Groups.csv`, `Lab_Nesting.csv` |
| Partages réels | 12 dossiers partagés dont les permissions pointent sur les `R-SHARE-*` | `Lab_Shares.csv` |
| Anomalies volontaires | 20 scénarios (SoD, cumul d'admins, mover mal traité, rôles vides, leaver sans matériel, comptes dormants, accès indirect via groupe imbriqué) | [`Lab_ANOMALIES.md`](sample-data/Lab_ANOMALIES.md) |

Les 21 comptes de démo de LDAP-App-Role-Audit ont été **fusionnés** dans `OU=Utilisateurs`
(une seule OU d'identités, comme en entreprise). `OU=Utilisateurs-Test` ne garde que les comptes
de test jetables (scénarios de bind, compte du coffre-fort).

![Applications du lab, 20 OU sous OU=Applications](screenshots/lab-applications-ou.png)

![Propriétés de l'OU Credit : la description est posée par le script](screenshots/lab-ou-credit-proprietes.png)

![OU=Utilisateurs après fusion : joiners, comptes de démo et comptes spéciaux](screenshots/lab-utilisateurs-fusion.png)

### 🎭 Rôles ajoutés pour les archétypes SoD

Quatre archétypes de séparation des tâches n'avaient aucun exemple dans le lab. Six rôles ont été
ajoutés aux données (`Lab_Applications.csv`, `Lab_Memberships.csv`) et créés avec les étapes `Apps` et
`Memberships`, dont quatre cumuls de démonstration (anomalies A17 à A20) :

| Archétype | Rôles | Cumul de démonstration |
|---|---|---|
| Attribuer un accès vs approuver la demande | `IAM-Provisioning`, `IAM-ApprobateurAcces` | `lgaillard` (A17) |
| Créer des comptes vs approuver leurs accès | `IAM-CreationComptes`, `IAM-ApprobateurAcces` | `zpetit` (A18) |
| Modifier des données de référence vs valider | `ERP-ModificationTiers`, `ERP-Approbateur` | `gfleury` (A19) |
| Déployer vs approuver un changement | `ITSM-Deploiement`, `ITSM-ApprobateurChangement` | `mkaci` (A20) |

![Création de l'OU IAM-Portail, des 6 rôles et des 11 appartenances](screenshots/roles-archetypes-creation.png)

### 🔗 La chaîne AGDLP (Compte → Global → Domaine local → Permission)

Un utilisateur accède à un partage uniquement via `G-<Département>` → `R-SHARE-*` → permissions du
dossier partagé. Ces groupes ne sont **pas** imbriqués dans les rôles applicatifs, sauf les profils
admin `G-ROLE-*` (voir plus bas).

![Membres de G-Credit (dont le mover Nicolas Perrin)](screenshots/lab-g-credit-membres.png)

![R-SHARE-CREDIT-RW contient G-Credit](screenshots/lab-r-share-credit-membres.png)

![Permissions du partage \\DC1\Credit : R-SHARE-CREDIT-RW, Système et Administrateurs](screenshots/lab-partage-credit-securite.png)

Les comptes `adm-*` ne sont plus membres directs des rôles Admin : ils sont dans un profil
`G-ROLE-*`, lui-même membre du rôle (`-Step Nesting`). L'accès est donc **indirect** : il n'apparaît
comme une personne dans l'audit qu'avec `Get-LdapAppRoleAudit.ps1 -ResolveNested` (voir
[LDAP-App-Role-Audit](https://github.com/Anne-LaureS/LDAP-App-Role-Audit)).

![Le rôle Credit-Admin ne contient qu'un groupe : G-ROLE-CREDIT-ADMIN](screenshots/lab-credit-admin-imbrication.png)

![Le profil G-ROLE-CREDIT-ADMIN ne contient que adm-snguyen](screenshots/lab-g-role-credit-admin-membres.png)

### 🔢 Ordre d'exécution

Chaque étape se lance d'abord avec `-WhatIf`, puis pour de vrai. Le « Résumé » final compte les
`Created` / `Exists` / `Skipped` / `Failed`.

Le lot JML (`HR_Feed_Banque.csv`) ne se lance **qu'une seule fois** et **après** `-Step Apps` : `New-Joiner.ps1` crée le compte avant de l'ajouter aux groupes, et le rejouer créerait des doublons (`croussel2`). `-Step Birthright` rattrape les groupes de base de comptes déjà créés et tient compte du département actuel des movers.

```powershell
.\Expand-LabApplications.ps1 -Step Apps          # OU applications + groupes-rôles
.\Expand-LabApplications.ps1 -Step Computers     # objets ordinateur des AssetTag du flux RH
.\Expand-LabApplications.ps1 -Step MergeUsers    # fusion des comptes de démo dans OU=Utilisateurs
.\Invoke-JMLBatch.ps1 -HRFeedCsv .\sample-data\HR_Feed_Banque.csv   # les 55 joiners (une seule fois)
.\Expand-LabApplications.ps1 -Step Birthright    # groupes de base (voir retour d'expérience)
.\Invoke-JMLBatch.ps1 -HRFeedCsv .\sample-data\HR_Feed_Banque_Reprise.csv   # movers + matériel
.\Expand-LabApplications.ps1 -Step Accounts      # comptes admin, service, dormants
.\Expand-LabApplications.ps1 -Step Memberships   # appartenances de rôle, dont les anomalies
.\Expand-LabApplications.ps1 -Step Groups        # G-*, G-ROLE-*, R-*
.\Expand-LabApplications.ps1 -Step Nesting       # profils admin dans les rôles Admin
.\Expand-LabApplications.ps1 -Step Shares        # dossiers partagés + permissions
```

![Étape Shares : 12 partages créés](screenshots/lab-shares-resume.png)

### 🚧 Limites connues

- Les comptes dormants ne portent pas de vraie date de dernière connexion : `lastLogonTimestamp`
  n'est pas modifiable dans AD, l'ancienneté est portée par la description du compte.
- L'anomalie A12 (comptes dormants, orphelins, leavers encore actifs) n'est détectée par aucun
  outil du portfolio à ce stade.
- La chaîne AGDLP (partages) n'est vérifiée par aucun outil du portfolio : c'est une base réaliste,
  pas une anomalie.

## ✅ Tests

Chaque push et chaque pull request lancent les tests ([`tests/`](tests/), Pester) sous **Windows
PowerShell 5.1 et sous PowerShell 7**. L'annuaire n'est pas joignable depuis GitHub Actions : les
tests le remplacent par un annuaire en mémoire (comptes, groupes, OU, postes) et par des doublures
des commandes du module `ActiveDirectory`. Chaque commande peut être mise en échec, y compris par
une erreur « non bloquante », comme le module en produit réellement.

| Fichier | Ce qu'il vérifie |
|---|---|
| [`Lifecycle.Tests.ps1`](tests/Lifecycle.Tests.ps1) | **Joiner** : convention de nommage (accents retirés), homonymes (`jdupont3`), accès du département, mot de passe temporaire (14 caractères, 4 catégories, générateur cryptographique), département absent du mapping, `-WhatIf`, aucun groupe attribué si la création est refusée. **Mover** : ancien accès retiré, nouveau ajouté, accès commun gardé, accès applicatif non justifié signalé ou retiré (`-RemoveUnjustified`), compte introuvable, échec d'un ajout. **Leaver** : compte désactivé en premier, groupes retirés, déplacement en `OU=Leavers` (créée au besoin), preuve avec délai et cible de 24 h, poste non rendu désactivé, aucune preuve si la désactivation ou un retrait échoue, `-WhatIf`. **Postes** et **lot RH** : chaque ligne vers le bon script, type d'action inconnu signalé sans arrêter le lot, colonnes Mover pour la micro-certification, mot de passe temporaire absent du rapport |
| [`Regression.Tests.ps1`](tests/Regression.Tests.ps1) | Le catalogue de provisioning, rejoué à partir de l'audit des rôles (LDAP-App-Role-Audit) et de la criticité (IAM-Access-Recertification), reproduit exactement [`Provisioning_Catalog.csv`](Provisioning_Catalog.csv) |
| [`OktaAuth.Tests.ps1`](tests/OktaAuth.Tests.ps1) | Synchronisation Okta : assertion JWT (claims RFC 7523, signature vérifiée, `jti` unique), demande du jeton avec une clé lue dans un coffre de test et le motif consigné, refus sans `ClientId` ou sans clé, aucune fuite de clé dans les erreurs, repli SSWS seulement si fourni, autorisations publiées limitées aux utilisateurs et aux groupes |
| [`Quality.Tests.ps1`](tests/Quality.Tests.ps1) | Analyse statique (PSScriptAnalyzer) de tous les scripts, zéro avertissement avec les réglages de [`PSScriptAnalyzerSettings.psd1`](PSScriptAnalyzerSettings.psd1), et encodage UTF-8 avec BOM |

Les scripts de synchronisation Okta (V2) ne sont pas couverts.

```powershell
Install-Module Pester -RequiredVersion 6.2.0 -Scope CurrentUser -SkipPublisherCheck
Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope CurrentUser
Invoke-Pester .\tests   # LDAP-App-Role-Audit et IAM-Access-Recertification clonés à côté pour le catalogue
```

## 🔐 Sécurité & précautions

- Comptes créés dans `OU=Utilisateurs,DC=society,DC=local` — une OU d'identités unique, distincte de
  `CN=Users` (conteneur intégré : Administrator, Domain Admins, et autres objets système par
  défaut). Les 21 comptes de démo de LDAP-App-Role-Audit y ont été fusionnés
  (`Expand-LabApplications.ps1 -Step MergeUsers`) ; `OU=Utilisateurs-Test` ne garde que les
  comptes de test jetables (scénarios de bind, compte de test du coffre-fort).
- Écritures via le module `ActiveDirectory` (`New-ADUser`, `Add/Remove-ADPrincipalGroupMembership`,
  `Disable/Enable-ADAccount`...) plutôt que du LDAP brut comme LDAP-App-Role-Audit — ce dernier
  reste agnostique du schéma pour un usage en lecture seule, mais pour des écritures réelles
  (création de compte, pose de mot de passe) le module AD est l'outil réellement utilisé en
  entreprise pour ce cas, plus sûr qu'un `ModifyRequest` LDAP brut avec mot de passe encodé
  manuellement en UTF-16LE.
- Mot de passe temporaire de 14 caractères tiré par le générateur cryptographique du système
  (jamais `Get-Random`, prévisible), les 4 catégories toujours présentes, `ChangePasswordAtLogon`
  forcé — jamais de mot de passe fixe/prévisible. Affiché uniquement
  dans la sortie console de `New-Joiner.ps1` (à communiquer directement à la personne
  concernée) : **jamais écrit dans un fichier persistant** — exclu du rapport de lot
  `JML_Run_Report.csv`, qui peut être relu par d'autres que la personne qui l'a exécuté.
- `Disable-Leaver.ps1` désactive le compte **avant** toute autre modification : l'accès est coupé
  même si une étape suivante échoue. Si un poste non rendu est déclaré, il désactive aussi l'objet
  ordinateur correspondant (`Set-DeviceStatus.ps1 -Reason NonRendu`) — un compte désactivé ne
  bloque pas un poste qui garde une session locale en cache.
- Toute erreur de l'annuaire arrête le script concerné : plusieurs commandes du module
  `ActiveDirectory` signalent un échec (droits insuffisants, par exemple) sans interrompre le
  script, qui annoncerait sinon un succès. Un Leaver dont la désactivation est refusée est donc en
  échec, et aucune preuve de départ n'est écrite.
- Chaque script retourne un objet résultat structuré, et l'orchestrateur n'interrompt jamais un
  traitement en lot sur une erreur individuelle : la ligne est en échec dans le rapport, les
  suivantes sont traitées.
- `-WhatIf` supporté de bout en bout (scripts unitaires et orchestrateur) pour dry-run avant
  toute écriture réelle contre l'annuaire.
- **Fichiers `.ps1`/`.json`/`.csv` en UTF-8 avec BOM** dès leur création, comme le reste du
  portfolio — Windows PowerShell 5.1 lit mal les accents sans ce marqueur en tête de fichier.

## 🌐 V2 — synchronisation Okta

**Les 3 scripts sont testés avec succès contre le tenant réel** (`Sync-OktaJoiner.ps1` —
création, idempotence sur relance, résolution et assignation de groupe par nom ;
`Sync-OktaMover.ps1` — diff de groupes CRM → ERP appliqué correctement ; `Sync-OktaLeaver.ps1` —
désactivation confirmée). AD reste la source de vérité ; l'idée est de répercuter chaque
événement JML vers
[Okta-SSO-Debug-Lab](https://github.com/Anne-LaureS/Okta-SSO-Debug-Lab) (même tenant, déjà
configuré) pour que le provisioning AD et l'authentification fédérée restent cohérents. Vérifié
au préalable : l'API Users Okta (création, désactivation, groupes) fait partie de la Lifecycle
Management incluse dans le plan Integrator Free utilisé — pas une fonctionnalité entreprise
verrouillée, contrairement à l'authentification déléguée AD envisagée puis écartée pour
AD-LDAP-Bind-Debug-Lab.

| Événement | Action AD (existante) | Script Okta (v2) | Endpoint Okta | Note |
|---|---|---|---|---|
| Joiner | `New-Joiner.ps1` | [`Sync-OktaJoiner.ps1`](Sync-OktaJoiner.ps1) | `POST /api/v1/users?activate=true` puis `PUT /api/v1/groups/{groupId}/users/{userId}` | Le login Okta doit correspondre à l'UPN AD (`sam@society.local`) pour corréler les deux comptes |
| Mover | `Update-Mover.ps1` | [`Sync-OktaMover.ps1`](Sync-OktaMover.ps1) | `DELETE /api/v1/groups/{old}/users/{id}` puis `PUT /api/v1/groups/{new}/users/{id}` | Réutilise `department-group-mapping.json` : les groupes Okta doivent porter exactement les mêmes noms que les groupes AD (résolution par nom via l'API, pas de fichier de correspondance séparé) |
| Leaver | `Disable-Leaver.ps1` | [`Sync-OktaLeaver.ps1`](Sync-OktaLeaver.ps1) | `POST /api/v1/users/{id}/lifecycle/deactivate` | Équivalent fonctionnel de `Disable-ADAccount` — récupérable via réactivation, pas une suppression |
| DeviceLost / DeviceFound | `Set-DeviceStatus.ps1` | — | — | Hors périmètre : Okta ne gère pas les objets ordinateur AD |

### 🔑 Sans jeton d'API : application de service OAuth 2.0 au moindre privilège

Les trois scripts n'utilisent plus de jeton d'API SSWS, qui agit avec tous les droits de la personne qui l'a
créé. Ils passent par une application de service dédiée, `iam-jml-provisioning`
([`okta/`](okta/)) :

- **Connexion** : `client_credentials` + `private_key_jwt`, jeton d'accès d'une heure.
- **Clé privée** : chiffrée dans le coffre d'[IAM-JIT-PAM](https://github.com/Anne-LaureS/IAM-JIT-PAM) ; chaque
  synchronisation la retire avec un motif consigné (« Synchronisation JML vers Okta : Joiner … »).
- **Autorisations** : `okta.users.manage` et `okta.groups.manage` seulement.
- **Rôle d'administration personnalisé** « JML - provisioning » : créer des utilisateurs, activer ou désactiver,
  voir les utilisateurs et les groupes, gérer l'appartenance aux groupes. Il est **limité à un ensemble de
  ressources** : tous les utilisateurs, et les seuls groupes des départements (CRM-Lecture, ERP-Utilisateur).

`-ApiToken` reste accepté, en repli explicite seulement.

Les applications de service du lab dans la console Okta, chacune avec son propre usage : `iam-jml-provisioning`,
seule à écrire ; `iam-lab-lecture`, pour les scripts en lecture ; `iam-debug-m2m`, pour la preuve CI :

<img src="screenshots/okta-jml-provisioning.png" alt="Console Okta, Applications : iam-jml-provisioning avec son ID client, à côté de iam-lab-lecture et iam-debug-m2m" width="300">

**Vérifié contre le tenant le 30/11/2026**, sur un utilisateur de test :

| Opération | Résultat |
|---|---|
| Joiner : création, ajout à CRM-Lecture ; relancé : pas de doublon | ✅ |
| Mover CRM → ERP : CRM-Lecture retiré, ERP-Utilisateur ajouté | ✅ |
| Leaver : utilisateur désactivé | ✅ |
| Groupes visibles | CRM-Lecture et ERP-Utilisateur seulement |
| Applications, politiques, journal système, création d'un groupe | ❌ 403 |
| Réinitialisation du mot de passe ou des facteurs MFA | ❌ 403 |
| Suppression d'un utilisateur désactivé | ❌ 403 |

Deux réglages manquaient lors de la mise en place ; les tests les ont fait apparaître :
- **Autorisation de groupe non accordée** : Okta délivrait un jeton sans `okta.groups.manage`, puis refusait
  toute opération sur les groupes (`insufficient_scope`).
- **Suppression comprise dans « modifier le cycle de vie »** : le rôle incluait la suppression des utilisateurs.
  Cette sous-permission est maintenant retirée. Un départ désactive, sans jamais supprimer.

Mise en place : `okta\New-OktaServiceKey.ps1` (clé au coffre, JWK à déclarer dans Okta), puis application
**API Services** dans Okta, avec les deux autorisations, le rôle et l'ensemble de ressources ci-dessus.

![Sync-OktaJoiner réussi contre le tenant réel](screenshots/okta-joiner-success.png)

![Sync-OktaMover réussi contre le tenant réel](screenshots/okta-mover-success.png)

![Sync-OktaLeaver réussi contre le tenant réel](screenshots/okta-leaver-success.png)

**Note pratique validée** : les groupes Okta ne se créent pas automatiquement comme côté AD —
il faut créer manuellement chaque groupe (`Directory > Groups` dans la console Okta) avec
exactement le même nom que son équivalent AD avant de synchroniser un département donné.

---

## 📜 Licence

Publié sous licence [MIT](LICENSE) © 2026 Anne-LaureS : réutilisation libre, à condition de conserver la
mention de copyright. Fourni « tel quel », sans garantie.
