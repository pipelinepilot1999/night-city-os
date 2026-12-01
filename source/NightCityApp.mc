// The app itself. Its only job is to hand the watch our view (the screen we draw).
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class NightCityApp extends Application.AppBase {
    function initialize() {
        AppBase.initialize();
    }

    // Called when the watch face starts: give the watch our drawing view.
    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        return [new NightCityView()];
    }

    // The on-watch settings menu (Watch Face -> DAYBURN -> Customize). See SettingsMenu.mc.
    function getSettingsView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] or Null {
        return [new DayburnSettingsMenu(), new DayburnSettingsDelegate()];
    }

    // Bedtime / wake-up settings were changed in the Garmin Connect app: redraw with them.
    function onSettingsChanged() as Void {
        WatchUi.requestUpdate();
    }
}
