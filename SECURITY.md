# Segurança e preservação de dados

## Atualizações

Desde a versão 1.0.8, a aplicação só aceita metadados de uma Release estável do repositório `ruialves93/Gestao_Horarios`. Rejeita APKs sem tamanho e SHA-256 válidos, endereços externos, duplicados, versões inválidas e respostas excessivas. O SHA-256 fornecido pelo GitHub deteta erros de transporte, mas não é considerado prova independente da autoria.

A verificação independente usa os certificados recolhidos e verificados pelo PackageManager do Android. O APK tem de ter o pacote original, uma compilação superior, a versão anunciada e exatamente o certificado SHA-256 `91893d1524ca9420ced1037b9beb87660328d05ee32a5deb056dfb49251a0cb9`, também presente na instalação atual. Uma troca de APK no GitHub por um ficheiro assinado com outra chave é recusada. O instalador Android volta a verificar a assinatura e pede confirmação ao utilizador.

O descarregamento usa HTTPS, valida os redirecionamentos para os servidores de ficheiros do GitHub, limita o tamanho e o tempo, e guarda o APK em cache privada. O FileProvider apenas permite partilhar a pasta desses APKs, com permissão de leitura. Não existe instalação silenciosa nem um caminho alternativo que ignore a verificação.

As instalações anteriores à 1.0.8 ainda usam o atualizador anterior; a primeira passagem para esta versão depende também da verificação de assinatura pelo instalador Android. Uma atualização mantém o identificador do pacote e o certificado, sem desinstalar, apagar ou recriar os dados existentes. Antes de uma atualização iniciada pelo atualizador novo é guardada uma cópia local validada.

## PIN e dados pessoais

O PIN é migrado para armazenamento protegido pelo Android Keystore/Keychain. Só é guardado um verificador PBKDF2-HMAC-SHA256 com sal aleatório, fora da base de dados portátil. A comparação usa a função de igualdade de tempo constante da biblioteca cryptography. Mantêm-se os PINs anteriores; os novos têm de ter 6 a 12 dígitos. As tentativas falhadas têm esperas crescentes, persistentes entre reinícios. Erros de leitura da segurança não permitem entrar na aplicação e não eliminam automaticamente as chaves.

Para mudar a segurança é exigida a autenticação atual. Após estar em segundo plano durante pelo menos um minuto, uma aplicação com bloqueio ativo volta a pedir autenticação. Um restauro de dados não substitui nem desativa o bloqueio do dispositivo.

As cópias locais e do Drive removem os campos de PIN e compactam a cópia para eliminar vestígios desses valores em páginas livres. Cópias antigas já exportadas não são alteradas retroativamente. Os restantes dados de horários e remuneração continuam num ficheiro SQLite portátil, sem encriptação ponta a ponta adicional: a proteção da conta Google e dos ficheiros exportados continua a ser necessária. Não foi introduzida encriptação dependente de uma chave exclusiva do telemóvel que impedisse recuperar os dados noutro dispositivo.

São recusados restauros acima de 64 MiB, estruturas incompatíveis, bases danificadas, triggers, views e tabelas virtuais. O restauro mantém confirmação explícita, transação atómica e cópia anterior. As cópias automáticas continuam a exigir a escolha da conta e dos dados antes de enviar.

O backup automático do sistema Android e a transferência automática de dados privados são excluídos; as cópias explícitas da aplicação permanecem disponíveis. A aplicação recusa tráfego HTTP e usa as autoridades certificadoras de sistema.

## Compilação e distribuição

As ações GitHub estão fixadas por SHA de commit completo, com permissões de leitura, credenciais de checkout não persistentes, SDK fixo e validação do lockfile. O CI não possui a chave de distribuição e apenas produz uma compilação de validação. Os alertas de dependências e as propostas Dependabot estão ativos, sem fusão automática. As novas Releases são imutáveis após publicação.

O certificado histórico foi preservado para manter atualizações compatíveis. A configuração de distribuição reutiliza a chave local existente e deve falhar se a chave estiver ausente; não deve gerar outra automaticamente. A chave histórica tem origem na configuração Android debug, embora os APKs de distribuição sejam compilados em modo release. Esta revisão não fez uma rotação de chave que quebrasse instalações existentes. Deve proteger-se a chave privada e a conta GitHub, incluindo autenticação multifator; a revisão não configurou os métodos pessoais de autenticação da conta.

`tools/publish_android.ps1` verifica testes, pacote, versão, assinatura fixa e correspondência do ficheiro carregado antes de publicar. Nenhuma chave privada, PIN, base de dados pessoal ou token deve entrar no repositório. As regras `.gitignore` excluem estes ficheiros.

## Alcance e limitações da revisão

Foram revistos os fluxos de atualização, autenticação, backup/restauro, manifesto e compilação. A consulta OSV das 115 dependências hospedadas verificadas não devolveu avisos conhecidos nas versões consultadas; não prova ausência de vulnerabilidades novas. Passaram 34 testes Flutter e 3 testes nativos, incluindo metadados, regras de aceitação de APKs, migração de dados/PIN, ficheiros de restauro incompatíveis e alinhamento do calendário. A análise estática e a compilação Android também foram verificadas. Não foi feito um ensaio num smartphone físico nem uma auditoria independente de penetração. A proteção não cobre comprometimento da chave privada, do sistema Android com privilégios elevados ou de contas de terceiros.

Referências: [Android PackageManager](https://developer.android.com/reference/android/content/pm/PackageManager), [GitHub Actions — utilização segura](https://docs.github.com/en/actions/reference/security/secure-use), [Releases imutáveis](https://docs.github.com/en/rest/repos/repos#enable-immutable-releases), [OSV](https://osv.dev/).
