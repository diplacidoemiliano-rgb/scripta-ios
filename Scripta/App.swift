import UIKit
import WebKit
import CoreLocation

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    var controller: ScriptaController?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let c = ScriptaController(); controller = c
        let w = UIWindow(frame: UIScreen.main.bounds); w.rootViewController = c; w.makeKeyAndVisible(); window = w
        return true
    }
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask { controller?.orientationMask ?? .portrait }
}

final class GoogleRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard [301,302,303].contains(response.statusCode), let u = request.url, u.scheme == "https", u.host == "script.googleusercontent.com", u.port == nil, u.user == nil, u.password == nil, task.originalRequest?.url?.host == "script.google.com" else { completionHandler(nil); return }
        var r = URLRequest(url: u); r.httpMethod = "GET"; completionHandler(r)
    }
}
final class ScriptaController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply, CLLocationManagerDelegate {
    typealias Reply = (Any?, String?) -> Void
    var orientationMask: UIInterfaceOrientationMask = .portrait
    private var web: WKWebView!
    private var entry: URL!
    private let gps = CLLocationManager()
    private var gpsReply: Reply?
    private var gpsTimer: DispatchWorkItem?
    private var exports: [String:(URL, FileHandle, Int)] = [:]
    private lazy var network: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 140; c.timeoutIntervalForResource = 170; c.httpShouldSetCookies = false; c.urlCache = nil; return URLSession(configuration: c, delegate: GoogleRedirect(), delegateQueue: nil) }()
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { orientationMask }
    override func viewDidLoad() {
        super.viewDidLoad(); view.backgroundColor = UIColor(red: 0.129, green: 0.290, blue: 0.278, alpha: 1)
        gps.delegate = self; gps.desiredAccuracy = kCLLocationAccuracyBest
        let config = WKWebViewConfiguration(); config.websiteDataStore = .default(); config.preferences.javaScriptCanOpenWindowsAutomatically = false
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "scriptaIOS")
        web = WKWebView(frame: .zero, configuration: config); web.navigationDelegate = self; web.uiDelegate = self; web.translatesAutoresizingMaskIntoConstraints = false; web.scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(web); NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), web.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor), web.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor)])
        do {
            // Fixed writable path, independent of the installation bundle UUID.
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("ScriptaWeb", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            entry = root.appendingPathComponent("index.html")
            guard let source = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web") else { throw NSError(domain: "Scripta", code: 1) }
            try Data(contentsOf: source).write(to: entry, options: .atomic)
            web.loadFileURL(entry, allowingReadAccessTo: root)
        } catch { showAlert("Avvio non riuscito: \(error.localizedDescription)") }
    }
    private func showAlert(_ text: String) { let a = UIAlertController(title: "SCRIPTA", message: text, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default)); present(a, animated: true) }
    private func local(_ u: URL?) -> Bool { guard let u = u, let e = entry else { return false }; return u.isFileURL && u.standardizedFileURL.path == e.standardizedFileURL.path }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if local(action.request.url) && action.targetFrame?.isMainFrame == true { decisionHandler(.allow); return }
        if action.navigationType == .linkActivated, let u = action.request.url, u.scheme == "https" { UIApplication.shared.open(u) }
        decisionHandler(.cancel)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let u = navigationAction.request.url, u.scheme == "https", navigationAction.navigationType == .linkActivated { UIApplication.shared.open(u) }; return nil
    }
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) { let a = UIAlertController(title: "SCRIPTA", message: message, preferredStyle: .alert); a.addAction(UIAlertAction(title: "OK", style: .default){_ in completionHandler()}); present(a, animated: true) }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) { let a = UIAlertController(title: "SCRIPTA", message: message, preferredStyle: .alert); a.addAction(UIAlertAction(title: "Annulla", style: .cancel){_ in completionHandler(false)}); a.addAction(UIAlertAction(title: "Conferma", style: .default){_ in completionHandler(true)}); present(a, animated: true) }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) { let a = UIAlertController(title: "SCRIPTA", message: prompt, preferredStyle: .alert); a.addTextField{$0.text = defaultText}; a.addAction(UIAlertAction(title: "Annulla", style: .cancel){_ in completionHandler(nil)}); a.addAction(UIAlertAction(title: "OK", style: .default){_ in completionHandler(a.textFields?.first?.text)}); present(a, animated: true) }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping Reply) {
        guard message.frameInfo.isMainFrame, local(message.frameInfo.request.url), let d = message.body as? [String:Any], let op = d["op"] as? String else { replyHandler(nil,"Origine non autorizzata"); return }
        switch op {
        case "cloud": cloud(d, replyHandler)
        case "gps": locate(replyHandler)
        case "gpsSettings": if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }; replyHandler(true,nil)
        case "rotate":
            orientationMask = (d["landscape"] as? Bool == true) ? .landscape : .portrait
            setNeedsUpdateOfSupportedInterfaceOrientations()
            view.window?.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: orientationMask)) { _ in }
            replyHandler(true,nil)
        case "begin":
            do { let id = UUID().uuidString; let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Scripta-"+id, isDirectory:true); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); let url = dir.appendingPathComponent("payload"); guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw NSError(domain:"Scripta",code:2) }; exports[id] = (url,try FileHandle(forWritingTo:url),0); replyHandler(id,nil) } catch { replyHandler(nil,error.localizedDescription) }
        case "append":
            guard let id = d["id"] as? String, var item = exports[id], let s = d["data"] as? String, s.count <= 400000, let b = Data(base64Encoded:s), item.2+b.count <= 512*1024*1024 else { replyHandler(nil,"Blocco o dimensione non validi"); return }
            do { try item.1.write(contentsOf:b); item.2 += b.count; exports[id] = item; replyHandler(true,nil) } catch { replyHandler(nil,error.localizedDescription) }
        case "abort": if let id = d["id"] as? String { cleanup(id) }; replyHandler(true,nil)
        case "finish":
            guard let id = d["id"] as? String, let item = exports[id], let name = d["name"] as? String, !name.isEmpty, name.count <= 180, !name.contains("/"), !name.contains("\\"), name != ".", name != "..", item.2 > 0 else { replyHandler(nil,"Nome o file non valido"); return }
            do { try item.1.close(); let dest = item.0.deletingLastPathComponent().appendingPathComponent(name); try FileManager.default.moveItem(at:item.0,to:dest); exports.removeValue(forKey:id); let a = UIActivityViewController(activityItems:[dest], applicationActivities:nil); a.popoverPresentationController?.sourceView = view; a.popoverPresentationController?.sourceRect = CGRect(x:view.bounds.midX,y:view.bounds.midY,width:1,height:1); a.completionWithItemsHandler = { _,_,_,_ in try? FileManager.default.removeItem(at:dest.deletingLastPathComponent()) }; guard presentedViewController == nil else { try? FileManager.default.removeItem(at:dest.deletingLastPathComponent()); replyHandler(nil,"Chiudi la finestra di sistema e riprova"); return }; present(a,animated:true); replyHandler(true,nil) } catch { cleanup(id); replyHandler(nil,error.localizedDescription) }
        default: replyHandler(nil,"Comando non supportato")
        }
    }
    private func cleanup(_ id:String) { if let item = exports.removeValue(forKey:id) { try? item.1.close(); try? FileManager.default.removeItem(at:item.0.deletingLastPathComponent()) } }
    private func cloud(_ d:[String:Any], _ reply:@escaping Reply) {
        guard let s = d["url"] as? String, s.range(of:#"^https://script\.google\.com/macros/s/[A-Za-z0-9_-]{20,250}/exec$"#, options:.regularExpression) != nil, let u = URL(string:s), let body = d["body"] as? String, body.utf8.count <= 900000 else { reply(nil,"Richiesta Cloud non valida"); return }
        var request = URLRequest(url:u); request.httpMethod = "POST"; request.setValue("text/plain; charset=UTF-8",forHTTPHeaderField:"Content-Type"); request.httpBody = Data(body.utf8)
        network.dataTask(with:request) { data,response,error in
            DispatchQueue.main.async {
                if let error = error { reply(nil,error.localizedDescription); return }
                guard let r = response as? HTTPURLResponse, (200...299).contains(r.statusCode), let data = data, data.count <= 1000000, let text = String(data:data,encoding:.utf8) else { reply(nil,"Risposta Google non valida: verifica il deployment"); return }
                reply(text,nil)
            }
        }.resume()
    }
    private func locate(_ reply:@escaping Reply) {
        guard gpsReply == nil else { reply(nil,"Ricerca GPS già in corso"); return }
        gpsReply = reply; let timer = DispatchWorkItem { [weak self] in self?.finishGPS(nil,"Tempo GPS scaduto") }; gpsTimer = timer; DispatchQueue.main.asyncAfter(deadline:.now()+20,execute:timer)
        switch gps.authorizationStatus { case .notDetermined: gps.requestWhenInUseAuthorization(); case .authorizedAlways,.authorizedWhenInUse: gps.requestLocation(); default: finishGPS(nil,"Permesso posizione negato: verifica Impostazioni") }
    }
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager) { guard gpsReply != nil else { return }; switch manager.authorizationStatus { case .authorizedAlways,.authorizedWhenInUse: manager.requestLocation(); case .denied,.restricted: finishGPS(nil,"Permesso posizione negato"); default: break } }
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]) { guard let p = locations.last, p.horizontalAccuracy >= 0 else { finishGPS(nil,"Posizione non disponibile"); return }; finishGPS(["lat":p.coordinate.latitude,"lon":p.coordinate.longitude,"accuracy":p.horizontalAccuracy,"time":p.timestamp.timeIntervalSince1970*1000],nil) }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error) { finishGPS(nil,error.localizedDescription) }
    private func finishGPS(_ data:Any?,_ error:String?) { let reply = gpsReply; gpsReply = nil; gpsTimer?.cancel(); gpsTimer = nil; gps.stopUpdatingLocation(); reply?(data,error) }
}
