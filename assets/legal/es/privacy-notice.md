_Esta es una traducción. El texto vinculante es la versión en inglés._

**Actualizado:** 25 de diciembre de 2026

AuTrade está diseñado para recoger el menor número de datos posible.

## Lo que se queda en tu dispositivo

- Tu frase semilla y tus claves privadas, cifradas con tu contraseña.
- Los ajustes de tu monedero, tu libreta de direcciones y tu historial de operaciones.

Nada de esto se envía al proyecto AuTrade ni a nadie más. Los ajustes se guardan en el almacenamiento de tu navegador o en los archivos de la app en tu dispositivo. AuTrade no usa cookies ni hace seguimiento.

## Lo que AuTrade no hace

- No hay cuentas de usuario, registro ni KYC.
- No hay analítica, seguimiento ni publicidad.
- No hay ningún servicio de bloqueo geográfico que lea tu ubicación o tu dirección IP.

## Lo que sale de tu dispositivo

Para funcionar, la app tiene que comunicarse con redes públicas y con algunos servicios que opera AuTrade:

- **Los nodos de blockchain** reciben tus direcciones públicas para leer saldos y difundir las transacciones que apruebas. Para ETH y USDC son nodos públicos operados por otros: ethereum-rpc.publicnode.com, eth.drpc.org y 1rpc.io. Para BTC serán servidores propios de AuTrade.
- **La red de intercambio entre pares** recibe tus órdenes públicas y los datos necesarios para completar un intercambio con otro operador. AuTrade opera dos de sus nodos semilla (seed1.autrade.io y seed2.autrade.io).
- **Las fuentes públicas de precios** reciben solicitudes de precios de mercado.
- **Los exploradores de bloques** (etherscan.io para ETH y USDC, blockchair.com para BTC, explorer.autrade.io para AU) reciben tu dirección o el ID de una transacción solo cuando abres un enlace hacia ellos. AuTrade todavía no muestra por sí mismo las transacciones anteriores de ETH y USDC, así que no envía tu dirección a ningún servicio de historial.
- **El servicio de descuento de AU** (relay.autrade.io) solo se usa cuando demuestras tener AU para la comisión del 0,05 % o consultas el saldo de AU de tu monedero. Recibe tu dirección AU, el mensaje que firmas con ella y la clave pública de tu monedero de operaciones, y lee el saldo de AU de la dirección en el nodo de AurumCoin propio de AuTrade. No guarda el mensaje firmado. Guarda el vínculo entre tu dirección AU y tu clave de operaciones, para que el descuento se renueve sin una firma nueva, hasta que lo desvincules o un vínculo más reciente lo sustituya (como máximo 3 monederos de operaciones por dirección AU). Para el límite diario de vínculos nuevos guarda un registro de cada vínculo nuevo durante unas 24 horas. Guarda direcciones y claves solo como hashes con clave, no como texto legible. La prueba que recibe tu contraparte muestra un código de referencia, no tu dirección AU.
- **La venta única de AU**, cuando se abra y solo si la usas, recibe la dirección AU que indiques y el pago en BTC que envíes a la dirección que te muestra. Guarda el pedido para la contabilidad: la dirección AU, el ID de la transacción del pago en BTC, el importe y las direcciones de envío, y la transacción que entrega el AU. Estos registros se guardan durante 7 años.
- **Los informes de errores y las sugerencias** solo salen de tu dispositivo cuando envías uno desde Informar de un error. Un informe contiene tu texto, la captura de pantalla (antes puedes tachar cualquier cosa privada; las pantallas con tu frase de recuperación nunca se capturan), tu dirección de correo si la das, y la versión de la app, la plataforma y el idioma. No contiene nombre de monedero, dirección, saldo, clave ni registro. Va al servicio de informes propio de AuTrade, que lo envía por correo a los desarrolladores y no guarda ninguna copia ni la dirección IP. El correo se queda en el buzón de los desarrolladores. Si diste tu dirección de correo y quieres que se borre tu informe, envía un informe nuevo desde Informar de un error con la misma dirección de correo y pídelo; borramos los dos.

## Registros de seguridad

Nuestros servidores registran direcciones IP en registros de seguridad para protegerse de ataques y las guardan hasta 30 días. No están vinculadas a un monedero, una dirección ni una operación.

Como cualquier servicio de internet, los servicios anteriores, incluidos los nuestros, pueden ver tu dirección IP mientras te responden. Puedes usar una VPN o Tor si quieres ocultarla.

## Menores de 18 años

AuTrade no está pensado para menores de 18 años ni para quien no haya alcanzado la mayoría de edad donde vive. Consulta los Términos del servicio, sección 3.

## Traducciones

Este aviso está escrito en inglés. Las traducciones se hacen con cuidado para que coincidan con el texto en inglés. Por razones legales, solo la versión en inglés es vinculante: si una traducción difiere de ella, rige la versión en inglés.

## Contacto

Para preguntas sobre privacidad, usa Informar de un error en la app o abre un issue en el repositorio público del código fuente del proyecto. No publiques datos privados en un issue público.
