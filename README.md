# ePubLibre para KOReader

Plugin experimental independiente para Kindle. La versión 0.7.4 guarda los EPUB en documents, evita sobrescribir títulos y limpia auxiliares de transferencias finalizadas. La limpieza de caché es opcional. El plugin se distribuye como actualización de una instalación 0.6.1 con instalador local 0.7.x. El catálogo histórico y el binario opcional aria2c se mantienen en el dispositivo. BASE-0.6.1.txt documenta el origen y los requisitos de esa instalación.

## Actualizar

Descarga epl-update.zip y compara su SHA-256 con el publicado. Copia el ZIP sin extraer a /mnt/us/epl-update.zip. En Settings selecciona Install local ZIP, verifica el hash y reinicia KOReader. Rollback permite recuperar la versión anterior. El ZIP contiene únicamente app.lua.

## Pruebas

Ejecuta sh test.sh con Python 3, texlua, zip y unzip. Los tests usan un catálogo sintético si falta el local y simulan aria2c. Para probar conectividad real usa Diagnostics → Run all & export. Consulta nodos públicos y solicita metadatos de Ubuntu durante hasta 90 segundos. La IP es visible para terceros y los registros de depuración pueden contener direcciones IP. Usa solamente material autorizado para compartir.

## Publicar

Cada push a main y cada pull request ejecuta pruebas y genera un artefacto. Para publicar una versión, sincroniza las versiones de build.py, los módulos y las pruebas. Sube el cambio a main. Si la versión ya existe, se conserva la publicación anterior. También se admite una etiqueta vX.Y.Z coincidente. GitHub Actions crea una release con el ZIP y su SHA-256. El empaquetado incluye únicamente los módulos de build.py. Si cambia la base, revisa esa lista y la compatibilidad del instalador. 

## Buscar y descargar desde la 0.8.1

Con Wi-Fi activo, abre Settings → Check for updates. La consulta es manual y pública. No requiere cuenta ni token. Si hay una versión estable superior, confirma la descarga. El plugin compara el tamaño y el SHA-256 publicados en GitHub antes de reemplazar /mnt/us/epl-update.zip. El código instalado queda intacto. Para instalar manualmente utiliza Install local ZIP. La prueba local simula las respuestas de GitHub.

Si usaste un token con la 0.8.0, puedes revocarlo y quitar github.token. La 0.8.1 ignora ese archivo.

## Comando opcional para la barra de Kindle

Guarda kindle/eplupdate.sh en /mnt/us/documents/eplupdate.sh. Con el Universal Hotfix y Wi-Fi activo, abre ePubLibre Update en la biblioteca Kindle. La primera ejecución también intenta registrar ;eplupdate superponiendo una copia temporal de kpp_sys_cmds.json mediante bind mount. No remonta la raíz en escritura. Reinicia la Kindle para retirar el registro. Abre otra vez el scriptlet para recuperarlo.

Si el firmware mantiene los comandos en memoria o impide el montaje, usa el acceso de la biblioteca. El resultado se guarda en /mnt/us/epl-update.txt. El comando verifica el ZIP con el SHA-256 de la misma publicación y nunca instala código. La verificación detecta corrupción, no protege contra una cuenta de publicación comprometida. Las pruebas simulan el montaje y GitHub. El registro requiere validación en el dispositivo.
