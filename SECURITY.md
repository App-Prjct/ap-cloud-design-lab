
# Security

## Supported versions

Security fixes apply only to the latest published version of the simulator and the `apcdl-export.sh` script.

## How to report a vulnerability

Do not open a public issue. Use GitHub's private vulnerability reporting feature: go to the repository page and select **Security → Report a vulnerability**. The report will only be visible to you and the maintainer.

If possible, include:

- The version of the simulator or script.
- What happens and how to reproduce it.
- The impact you observed (for example, data that the script should not collect).

Do not attach export files from real accounts. If an example is needed, use an anonymized export or a test environment.

## What qualifies as a vulnerability

- The script performs an operation that is not read-only.
- The script collects or writes a secret to the output file, such as a pre-shared key, customer gateway configuration, BGP or MACsec keys, user data, policies, or certificates.
- The simulator sends data from an imported environment to destinations other than those described in the [Disclaimer](DISCLAIMER.md).
- A specially crafted import file executes code in the browser.

Simulation errors (where a trace differs from actual AWS behavior) are not security vulnerabilities and should be reported as regular issues.


# Sicurezza

## Versioni supportate

Le correzioni di sicurezza riguardano solo l'ultima versione pubblicata del simulatore e dello script `apcdl-export.sh`.

## Come segnalare una vulnerabilità

Non aprire una issue pubblica. Usa la segnalazione privata di GitHub: nella pagina del repository vai su **Security → Report a vulnerability**. La segnalazione resta visibile solo a te e al manutentore.

Indica, se puoi:

- la versione del simulatore o dello script;
- che cosa succede e come riprodurlo;
- l'impatto che vedi (per esempio un dato che lo script non dovrebbe raccogliere).

Non allegare file di export di account reali: se serve un esempio, usa un export anonimizzato o un ambiente di prova.

## Cosa conta come vulnerabilità

- Lo script esegue un'operazione che non è di sola lettura.
- Lo script raccoglie o scrive nel file un segreto: pre-shared key, configurazione del customer gateway, chiavi BGP o MACsec, user data, policy, certificati.
- Il simulatore invia dati dell'ambiente importato verso indirizzi diversi da quelli descritti nelle [avvertenze](DISCLAIMER.md).
- Un file di import costruito ad arte esegue codice nel browser.

Gli errori di simulazione (una traccia diversa dal comportamento reale di AWS) non sono vulnerabilità: segnalali come issue normali.
