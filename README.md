# ePubLibre para KOReader

Plugin experimental independiente para Kindle. La versión 0.7.4 guarda los EPUB en documents, evita sobrescribir títulos y limpia auxiliares de transferencias finalizadas. La limpieza de caché es opcional. El plugin se distribuye como actualización de una instalación 0.6.1 con instalador local 0.7.x. El catálogo histórico y el binario opcional aria2c se mantienen en el dispositivo. BASE-0.6.1.txt documenta el origen y los requisitos de esa instalación.

## Actualizar

Descarga epl-update.zip y compara su SHA-256 con el publicado. Copia el ZIP sin extraer a /mnt/us/epl-update.zip. En Settings selecciona Install local ZIP, verifica el hash y reinicia KOReader. Rollback permite recuperar la versión anterior. El ZIP contiene únicamente app.lua.

## Pruebas

Ejecuta sh test.sh con Python 3, texlua, zip y unzip. Los tests usan un catálogo sintético si falta el local y simulan aria2c. Para probar conectividad real usa Diagnostics → Run all & export. Consulta nodos públicos y solicita metadatos de Ubuntu durante hasta 90 segundos. La IP es visible para terceros y los registros de depuración pueden contener direcciones IP. Usa solamente material autorizado para compartir.

## Publicar

Cada push a main y cada pull request ejecuta pruebas y genera un artefacto. Para publicar una versión, sincroniza las versiones de build.py, los módulos y las pruebas. Sube el cambio a main. Si la versión ya existe, se conserva la publicación anterior. También se admite una etiqueta vX.Y.Z coincidente. GitHub Actions crea una release con el ZIP y su SHA-256. El empaquetado incluye únicamente los módulos de build.py. Si cambia la base, revisa esa lista y la compatibilidad del instalador. 

## Buscar y descargar desde la 0.8.0

Crea un token de GitHub de tipo fine-grained limitado a Nimirandad/epublibre con Contents en Read-only y sin permisos adicionales. Guarda solo su valor como texto plano en /mnt/us/koreader/plugins/epublibre.koplugin/github.token mediante SFTP. Este archivo es legible por quien tenga acceso al almacenamiento del Kindle. Usa caducidad corta, revócalo si pierdes el dispositivo y evita incluirlo en copias compartidas.

Con Wi-Fi activo, abre Settings → Check for updates. Si hay una versión estable superior, confirma la descarga. El plugin compara el tamaño y el SHA-256 publicados en GitHub antes de reemplazar /mnt/us/epl-update.zip. El código instalado queda intacto. Para instalar manualmente utiliza Install local ZIP. La prueba de red local simula las respuestas de GitHub.
