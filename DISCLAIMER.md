# Disclaimer

AP Cloud Design Lab is a personal and independent project. It is not a product, service, or official position of any employer, client, or other organization.

## Not affiliated with AWS

AP Cloud Design Lab is not affiliated with, sponsored by, or endorsed by Amazon Web Services (AWS). AWS, Amazon VPC, AWS Transit Gateway, AWS Direct Connect, Amazon Route 53, and other service names mentioned are trademarks of Amazon.com, Inc. or its affiliates and are used solely to identify the services with which the simulator works.

## This is a simulation

- The simulator reproduces AWS network behavior based on publicly available documentation, but it remains a model. Some features are simplified or not implemented, and actual behavior may change over time.
- Results are intended for studying, designing, and discussing an architecture. They do not replace validation in a real environment, AWS tools (such as VPC Reachability Analyzer), connectivity tests, or your organization's change management process.
- Before making any changes to a real environment, verify your conclusions against the official AWS documentation.

## Terraform, CloudFormation, and draw.io exports

- Exports are intended as a starting point: review and adapt them before use.
- Exports generated from an environment imported from a real AWS account are intended for documentation purposes. **Do not apply them to the existing environment**: doing so could create duplicate or conflicting resources.

## Importing real environments and data

- The `apcdl-export.sh` script performs read-only operations and does not collect secrets. Details about what it does and does not collect are available in the [import documentation](docs/IMPORT-AWS.md).
- The generated file contains sensitive network information, including IP address ranges, resource names, and account IDs. Handle it accordingly and delete it from CloudShell after downloading it.
- The file is read and processed entirely within your browser. To share results, use anonymized exports.
- Before importing an account, verify that your organization's policies allow it and, if the account belongs to a client, that your agreements with the client permit it. The person running the script is responsible for this verification.

## AI assistant

The assistant uses a language model that you select and install yourself (LM Studio). Its explanations may be inaccurate or incorrect: the traces calculated by the simulator remain the source of truth. If you enable "Attach topology", the topology description is sent to the address you have configured (your own computer by default).

## How it was developed

The design, specifications, and behavioral validation were carried out by the author. The code was written with the assistance of an AI assistant and verified through automated tests and against AWS documentation.

## No warranty

The software is provided "as is", without warranties of any kind, express or implied, including warranties of accuracy, completeness, or fitness for a particular purpose. To the fullest extent permitted by applicable law, the author shall not be liable for any direct or indirect damages arising from the use of the software, its results, or its exports. The terms governing the use of the code are set out in the license in the [LICENSE](LICENSE) file.

## Reporting issues

Simulation bugs and feature requests should be submitted as issues. For security vulnerabilities, please follow the instructions in [SECURITY.md](SECURITY.md).



# Avvertenze

AP Cloud Design Lab è un progetto personale e indipendente. Non è un prodotto, un servizio né una posizione ufficiale di alcun datore di lavoro, cliente o altra organizzazione.

## Non affiliato ad AWS

AP Cloud Design Lab non è affiliato ad Amazon Web Services, né sponsorizzato o approvato da AWS. AWS, Amazon VPC, AWS Transit Gateway, AWS Direct Connect, Amazon Route 53 e gli altri nomi di servizi citati sono marchi di Amazon.com, Inc. o delle sue affiliate e sono usati solo per indicare con quali servizi il simulatore lavora.

## È una simulazione

- Il simulatore riproduce il comportamento della rete AWS secondo la documentazione pubblica, ma resta un modello. Alcune funzioni sono semplificate o assenti, e il comportamento reale può cambiare nel tempo.
- I risultati servono per studiare, progettare e discutere un'architettura. Non sostituiscono le verifiche sull'ambiente reale, gli strumenti di AWS (per esempio VPC Reachability Analyzer), i test di collegamento né il processo di change management della tua organizzazione.
- Prima di qualsiasi modifica a un ambiente reale, verifica le conclusioni con la documentazione ufficiale di AWS.

## Export Terraform, CloudFormation e draw.io

- Gli export sono un punto di partenza: rileggili e adattali prima di usarli.
- Gli export di un ambiente importato da un account reale servono come documentazione. **Non applicarli sull'ambiente esistente**: potrebbero creare risorse duplicate o in conflitto.

## Import di ambienti reali e dati

- Lo script `apcdl-export.sh` usa solo operazioni di lettura e non raccoglie segreti. Il dettaglio di cosa raccoglie e cosa no è nella [documentazione dell'import](docs/IMPORT-AWS.md).
- Il file prodotto contiene informazioni riservate sulla rete: piani di indirizzamento, nomi delle risorse, ID degli account. Trattalo di conseguenza e cancellalo da CloudShell dopo il download.
- Il file viene letto ed elaborato solo nel tuo browser. Per condividere un risultato usa gli export anonimizzati.
- Prima di importare un account verifica che le policy della tua organizzazione lo consentano e, se l'account appartiene a un cliente, che lo consentano gli accordi con il cliente. La responsabilità di questa verifica è di chi lancia lo script.

## Assistente AI

L'assistente usa un modello linguistico che scegli e installi tu (LM Studio). Le sue spiegazioni possono essere imprecise o sbagliate: le tracce calcolate dal simulatore restano il riferimento. Se attivi «Allega topologia», la descrizione della topologia viene inviata all'indirizzo che hai configurato (di default il tuo computer).

## Come è stato sviluppato

Progettazione, specifiche e verifica dei comportamenti sono dell'autore. Il codice è stato scritto con l'aiuto di un assistente AI e controllato con test automatici e con la documentazione di AWS.

## Nessuna garanzia

Il software è fornito «così com'è», senza garanzie di alcun tipo, esplicite o implicite, comprese quelle di correttezza, completezza e idoneità a uno scopo particolare. Nei limiti massimi consentiti dalla legge applicabile, l'autore non è responsabile di danni diretti o indiretti derivanti dall'uso del software, dei suoi risultati o degli export. Le condizioni d'uso del codice sono quelle della licenza nel file [LICENSE](LICENSE).

## Segnalazioni

Errori di simulazione e richieste vanno aperti come issue. Per le vulnerabilità di sicurezza segui il file [SECURITY.md](SECURITY.md).
