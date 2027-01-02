"""Güncelleme sayfasının metni. Her yeni sürüm başa eklenir: (sürüm, tarih, {dil: maddeler}); her dilde madde sayısı aynıdır.
Sayfada yalnız yayımlanan sürüme kadar olanlar görünür, yani yeni sürümün maddeleri önceden yazılabilir."""
DILLER = ("en", "tr", "de", "es", "fr", "pt")
# başlık, giriş, menüdeki ad, ana sayfaya dönüş, en yeni sürümün etiketi, dosyalar
SAYFA = {
 "en": ("What's new", "Every released version and what it changed.", "What's new", "Home", "Latest", "Files"),
 "tr": ("Güncellemeler", "Yayımlanan her sürüm ve getirdikleri.", "Güncellemeler", "Ana sayfa", "En yeni", "Dosyalar"),
 "de": ("Neuigkeiten", "Alle veröffentlichten Versionen und ihre Änderungen.", "Neuigkeiten", "Startseite", "Aktuell", "Dateien"),
 "es": ("Novedades", "Todas las versiones publicadas y lo que cambió en cada una.", "Novedades", "Inicio", "Más reciente", "Archivos"),
 "fr": ("Nouveautés", "Toutes les versions publiées et ce qu'elles ont changé.", "Nouveautés", "Accueil", "Dernière", "Fichiers"),
 "pt": ("Novidades", "Todas as versões publicadas e o que mudou em cada uma.", "Novidades", "Início", "Mais recente", "Arquivos"),
}
GUNCELLEMELER = [
 ("0.8.2", "2027-01-02", {
  "en": ["A new logo: the cube is now complete. Machines also show it at startup once QEMU is updated in the app (Mac and Windows)."],
  "tr": ["Yeni logo: küp artık tam. Uygulamadan QEMU güncellenince makineler de açılırken onu gösterir (Mac ve Windows)."],
  "de": ["Neues Logo: Der Würfel ist jetzt vollständig. Auch Maschinen zeigen es beim Start, sobald QEMU in der App aktualisiert ist (Mac und Windows)."],
  "es": ["Logotipo nuevo: el cubo ya está completo. Las máquinas también lo muestran al arrancar cuando se actualiza QEMU en la app (Mac y Windows)."],
  "fr": ["Nouveau logo : le cube est maintenant complet. Les machines l'affichent aussi au démarrage après la mise à jour de QEMU dans l'app (Mac et Windows)."],
  "pt": ["Novo logotipo: o cubo agora está completo. As máquinas também o mostram ao iniciar depois de atualizar o QEMU no app (Mac e Windows)."]}),
 ("0.8.1", "2027-01-01", {
  "en": ["Installing pfSense no longer freezes while it looks for disks."],
  "tr": ["pfSense kurulumu artık diskleri ararken donmuyor."],
  "de": ["Die Installation von pfSense friert bei der Suche nach Festplatten nicht mehr ein."],
  "es": ["La instalación de pfSense ya no se congela al buscar los discos."],
  "fr": ["L'installation de pfSense ne se fige plus pendant la recherche des disques."],
  "pt": ["A instalação do pfSense não trava mais ao procurar os discos."]}),
 ("0.8.0", "2027-01-01", {
  "en": ["Up to four network cards per machine.", "Networks between machines: put a firewall such as pfSense in front of your other machines. Needs QEMU 9.2 or later.", "Add up to four extra disks and enlarge existing ones. Snapshots include them.", "New machine: an option for systems other than Windows and Linux, such as pfSense and FreeBSD."],
  "tr": ["Bir makineye dört ağ kartına kadar takılabilir.", "Makineler arası ağ: pfSense gibi bir güvenlik duvarını öbür makinelerinin önüne koy. QEMU 9.2 ya da yenisi gerekir.", "Dört ek diske kadar tak, var olan diski büyüt. Anlık görüntüler onları da saklar.", "Yeni makinede Windows ve Linux dışındaki sistemler için seçenek: pfSense, FreeBSD gibi."],
  "de": ["Bis zu vier Netzwerkkarten pro Maschine.", "Netzwerke zwischen Maschinen: Stelle eine Firewall wie pfSense vor deine anderen Maschinen. Braucht QEMU 9.2 oder neuer.", "Bis zu vier zusätzliche Festplatten anschließen und vorhandene vergrößern. Snapshots sichern sie mit.", "Neue Maschine: Auswahl für andere Systeme als Windows und Linux, etwa pfSense und FreeBSD."],
  "es": ["Hasta cuatro tarjetas de red por máquina.", "Redes entre máquinas: pon un cortafuegos como pfSense delante de tus otras máquinas. Requiere QEMU 9.2 o posterior.", "Añade hasta cuatro discos y amplía los que ya tienes. Las instantáneas también los guardan.", "Máquina nueva: opción para sistemas distintos de Windows y Linux, como pfSense y FreeBSD."],
  "fr": ["Jusqu'à quatre cartes réseau par machine.", "Réseaux entre machines : placez un pare-feu comme pfSense devant vos autres machines. Nécessite QEMU 9.2 ou plus récent.", "Ajoutez jusqu'à quatre disques et agrandissez les disques existants. Les instantanés les incluent.", "Nouvelle machine : une option pour les systèmes autres que Windows et Linux, comme pfSense et FreeBSD."],
  "pt": ["Até quatro placas de rede por máquina.", "Redes entre máquinas: coloque um firewall como o pfSense na frente das suas outras máquinas. Requer QEMU 9.2 ou mais recente.", "Adicione até quatro discos e aumente os existentes. Os instantâneos também os guardam.", "Nova máquina: opção para sistemas além do Windows e do Linux, como pfSense e FreeBSD."]}),
 ("0.7.2", "2026-12-31", {
  "en": ["The app now runs on ARM computers with Windows 11 or Linux.", "On Linux, a machine starts without sound if the PipeWire sound service is not running. Before, it did not start at all."],
  "tr": ["Uygulama artık ARM işlemcili Windows 11 ve Linux bilgisayarlarda da çalışır.", "Linux'ta PipeWire ses hizmeti çalışmıyorsa makine sessiz açılır. Eskiden hiç açılmıyordu."],
  "de": ["Die App läuft jetzt auch auf ARM-Computern mit Windows 11 oder Linux.", "Unter Linux startet eine Maschine ohne Ton, wenn der Tondienst PipeWire nicht läuft. Vorher startete sie gar nicht."],
  "es": ["La app funciona ahora en ordenadores ARM con Windows 11 o Linux.", "En Linux, la máquina arranca sin sonido si el servicio PipeWire no está activo. Antes no arrancaba."],
  "fr": ["L'app fonctionne désormais sur les ordinateurs ARM avec Windows 11 ou Linux.", "Sous Linux, la machine démarre sans son si le service PipeWire n'est pas actif. Avant, elle ne démarrait pas."],
  "pt": ["O app agora funciona em computadores ARM com Windows 11 ou Linux.", "No Linux, a máquina liga sem som se o serviço PipeWire não estiver ativo. Antes, ela não ligava."]}),
 ("0.7.0", "2026-12-30", {
  "en": ["Lite and Pro subscriptions opened. Everything is free for the first 14 days.", "A License window shows the days left and takes your key."],
  "tr": ["Lite ve Pro abonelikleri açıldı. İlk 14 gün her şey ücretsiz.", "Lisans penceresi kalan günü gösterir, anahtarını oraya girersin."],
  "de": ["Die Abos Lite und Pro sind da. In den ersten 14 Tagen ist alles kostenlos.", "Ein Lizenzfenster zeigt die restlichen Tage und nimmt deinen Schlüssel an."],
  "es": ["Ya están las suscripciones Lite y Pro. Los primeros 14 días todo es gratis.", "Una ventana de licencia muestra los días que quedan y recibe tu clave."],
  "fr": ["Les abonnements Lite et Pro sont ouverts. Tout est gratuit pendant 14 jours.", "Une fenêtre de licence indique les jours restants et reçoit votre clé."],
  "pt": ["As assinaturas Lite e Pro foram abertas. Nos primeiros 14 dias, tudo é grátis.", "Uma janela de licença mostra os dias restantes e recebe a sua chave."]}),
 ("0.6.3", "2026-12-30", {
  "en": ["Connect your AI by name: ChatGPT, Gemini, Claude or Ollama.", "The AI team only deals with your machine and turns down anything else."],
  "tr": ["Yapay zekanı adıyla bağla: ChatGPT, Gemini, Claude ya da Ollama.", "Yapay zeka ekibi yalnız makinenle ilgilenir, başka işlere girmez."],
  "de": ["Verbinde deine KI beim Namen: ChatGPT, Gemini, Claude oder Ollama.", "Das KI-Team kümmert sich nur um deine Maschine und lehnt anderes ab."],
  "es": ["Conecta tu IA por su nombre: ChatGPT, Gemini, Claude u Ollama.", "El equipo de IA solo se ocupa de tu máquina y rechaza lo demás."],
  "fr": ["Connectez votre IA par son nom : ChatGPT, Gemini, Claude ou Ollama.", "L'équipe d'IA ne s'occupe que de votre machine et refuse le reste."],
  "pt": ["Conecte a sua IA pelo nome: ChatGPT, Gemini, Claude ou Ollama.", "A equipe de IA cuida só da sua máquina e recusa o resto."]}),
 ("0.6.2", "2026-12-30", {
  "en": ["The app speaks six languages: English, Turkish, German, Spanish, French and Portuguese.", "Updates come from a new address. Versions 0.6.1 and older do not update themselves; download the new version here."],
  "tr": ["Uygulama altı dilde: Türkçe, İngilizce, Almanca, İspanyolca, Fransızca ve Portekizce.", "Güncellemeler yeni bir adresten gelir. 0.6.1 ve öncesi kendiliğinden güncellenmez; yeni sürümü buradan indir."],
  "de": ["Die App spricht sechs Sprachen: Deutsch, Englisch, Türkisch, Spanisch, Französisch und Portugiesisch.", "Updates kommen von einer neuen Adresse. Version 0.6.1 und älter aktualisieren sich nicht selbst; lade die neue Version hier."],
  "es": ["La app habla seis idiomas: español, inglés, turco, alemán, francés y portugués.", "Las actualizaciones llegan desde otra dirección. La 0.6.1 y anteriores no se actualizan solas; descarga aquí la nueva versión."],
  "fr": ["L'app parle six langues : français, anglais, turc, allemand, espagnol et portugais.", "Les mises à jour viennent d'une nouvelle adresse. La 0.6.1 et les précédentes ne se mettent pas à jour seules ; téléchargez la nouvelle version ici."],
  "pt": ["O app fala seis idiomas: português, inglês, turco, alemão, espanhol e francês.", "As atualizações vêm de um novo endereço. A 0.6.1 e anteriores não se atualizam sozinhas; baixe a nova versão aqui."]}),
 ("0.6.1", "2026-12-30", {
  "en": ["Machines start with a logo you can choose instead of technical text (Mac and Windows).", "Windows installed by the app no longer encrypts its disk on its own."],
  "tr": ["Makineler teknik yazılar yerine senin seçebildiğin bir logoyla açılır (Mac ve Windows).", "Uygulamanın kurduğu Windows, diskini kendiliğinden şifrelemez."],
  "de": ["Maschinen starten mit einem wählbaren Logo statt mit technischem Text (Mac und Windows).", "Von der App installiertes Windows verschlüsselt seine Festplatte nicht mehr von selbst."],
  "es": ["Las máquinas arrancan con un logotipo que puedes elegir en lugar de texto técnico (Mac y Windows).", "El Windows que instala la app ya no cifra su disco por su cuenta."],
  "fr": ["Les machines démarrent avec un logo au choix au lieu de texte technique (Mac et Windows).", "Le Windows installé par l'app ne chiffre plus son disque de lui-même."],
  "pt": ["As máquinas ligam com um logotipo que você escolhe em vez de texto técnico (Mac e Windows).", "O Windows instalado pelo app não criptografa mais o disco sozinho."]}),
 ("0.6.0", "2026-12-29", {
  "en": ["One-click Windows 11 on Mac.", "3D on Mac: DirectX 11 and OpenGL in Windows, OpenGL in Linux.", "Drivers, clipboard, Mac folder and printers for Windows in a single setup.", "Windows 11 with a virtual TPM on Linux computers."],
  "tr": ["Mac'te tek tıkla Windows 11.", "Mac'te 3B: Windows'ta DirectX 11 ve OpenGL, Linux'ta OpenGL.", "Windows için sürücüler, pano, Mac klasörü ve yazıcılar tek kurulumda.", "Linux bilgisayarda sanal TPM'li Windows 11."],
  "de": ["Windows 11 mit einem Klick auf dem Mac.", "3D auf dem Mac: DirectX 11 und OpenGL in Windows, OpenGL in Linux.", "Treiber, Zwischenablage, Mac-Ordner und Drucker für Windows in einer Installation.", "Windows 11 mit virtuellem TPM auf Linux-Computern."],
  "es": ["Windows 11 con un clic en Mac.", "3D en Mac: DirectX 11 y OpenGL en Windows, OpenGL en Linux.", "Controladores, portapapeles, carpeta del Mac e impresoras para Windows en una sola instalación.", "Windows 11 con TPM virtual en ordenadores Linux."],
  "fr": ["Windows 11 en un clic sur Mac.", "3D sur Mac : DirectX 11 et OpenGL dans Windows, OpenGL dans Linux.", "Pilotes, presse-papiers, dossier du Mac et imprimantes pour Windows en une seule installation.", "Windows 11 avec TPM virtuel sur les ordinateurs Linux."],
  "pt": ["Windows 11 com um clique no Mac.", "3D no Mac: DirectX 11 e OpenGL no Windows, OpenGL no Linux.", "Drivers, área de transferência, pasta do Mac e impressoras para o Windows em uma só instalação.", "Windows 11 com TPM virtual em computadores Linux."]}),
 ("0.5.0", "2026-12-29", {
  "en": ["First public version, for Mac, Windows and Linux."], "tr": ["Herkese açık ilk sürüm: Mac, Windows ve Linux."], "de": ["Erste öffentliche Version für Mac, Windows und Linux."],
  "es": ["Primera versión pública, para Mac, Windows y Linux."], "fr": ["Première version publique, pour Mac, Windows et Linux."], "pt": ["Primeira versão pública, para Mac, Windows e Linux."]}),
]
