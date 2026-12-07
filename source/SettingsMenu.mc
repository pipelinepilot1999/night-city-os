// DAYBURN's on-watch settings menu.
//
// Reached from the watch itself: touch and hold the watch face (or hold UP) -> Watch Face ->
// DAYBURN -> Customize. It lets you pick a colour theme and glitch strength, change the bedtime and wake-up time (in 30-minute
// steps) and choose whether to use the watch's own profile sleep times instead.
// The same three settings are also editable in the Garmin Connect app for store installs.
import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// The four colour themes, in the same order as the Theme setting (0-3).
const DAYBURN_THEME_NAMES = ["Cyan / Magenta", "Acid Green / Orange", "Gold / Purple", "Blood Red / White"];
// Glitch strength choices, in the same order as the GlitchLevel setting (0-2).
const DAYBURN_GLITCH_NAMES = ["Off", "Subtle", "Full"];

// Minutes after midnight -> "21:00"
function dayburnTimeLabel(minutes as Number) as String {
    return (minutes / 60).format("%02d") + ":" + (minutes % 60).format("%02d");
}

// Read a minutes setting, or use the default if it's missing.
function dayburnMinutes(key as String, fallback as Number) as Number {
    var v = Application.Properties.getValue(key);
    return (v instanceof Number) ? v : fallback;
}

// A saved choice number (0 to count-1), or the fallback if it's missing or out of range.
function dayburnChoice(key as String, count as Number, fallback as Number) as Number {
    var t = dayburnMinutes(key, fallback);
    return (t >= 0 && t < count) ? t : fallback;
}

// The main menu: Colour theme, Bedtime, Wake-up time, Use watch profile times.
class DayburnSettingsMenu extends WatchUi.Menu2 {
    function initialize() {
        Menu2.initialize({:title => "DAYBURN"});
        addItem(new WatchUi.MenuItem("Colour theme",
            (DAYBURN_THEME_NAMES as Array<String>)[dayburnChoice("Theme", 4, 0)], :theme, null));
        addItem(new WatchUi.MenuItem("Glitch strength",
            (DAYBURN_GLITCH_NAMES as Array<String>)[dayburnChoice("GlitchLevel", 3, 2)], :glitch, null));
        addItem(new WatchUi.MenuItem("Bedtime",
            dayburnTimeLabel(dayburnMinutes("BedTimeMin", 1260)), :bed, null));
        addItem(new WatchUi.MenuItem("Wake-up time",
            dayburnTimeLabel(dayburnMinutes("WakeTimeMin", 240)), :wake, null));
        var useProfile = Application.Properties.getValue("UseProfileTimes");
        addItem(new WatchUi.ToggleMenuItem("Use profile times", null, :profile,
            (useProfile instanceof Boolean) ? useProfile : false, null));
    }
}

// What happens when you pick something in the main menu.
class DayburnSettingsDelegate extends WatchUi.Menu2InputDelegate {
    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :theme) {
            openChoiceList(item, "Theme", "Colour theme", DAYBURN_THEME_NAMES as Array<String>, 0);
        } else if (id == :glitch) {
            openChoiceList(item, "GlitchLevel", "Glitch strength", DAYBURN_GLITCH_NAMES as Array<String>, 2);
        } else if (id == :bed) {
            openTimeList(item, "BedTimeMin", 1260, "Bedtime");
        } else if (id == :wake) {
            openTimeList(item, "WakeTimeMin", 240, "Wake-up time");
        } else if (id == :profile && item instanceof WatchUi.ToggleMenuItem) {
            Application.Properties.setValue("UseProfileTimes", item.isEnabled());
        }
    }

    // Show a list of named choices (themes, glitch strength), starting on the current one.
    private function openChoiceList(item as WatchUi.MenuItem, key as String, title as String,
                                    names as Array<String>, fallback as Number) as Void {
        var list = new WatchUi.Menu2({:title => title});
        for (var t = 0; t < names.size(); t++) {
            list.addItem(new WatchUi.MenuItem(names[t], null, t, null));
        }
        list.setFocus(dayburnChoice(key, names.size(), fallback));
        WatchUi.pushView(list, new DayburnChoiceDelegate(item, key, names), WatchUi.SLIDE_LEFT);
    }

    // Show a list of times every 30 minutes, starting on the current choice.
    private function openTimeList(item as WatchUi.MenuItem, key as String, fallback as Number,
                                  title as String) as Void {
        var current = dayburnMinutes(key, fallback);
        var list = new WatchUi.Menu2({:title => title});
        for (var m = 0; m < 24 * 60; m += 30) {
            list.addItem(new WatchUi.MenuItem(dayburnTimeLabel(m), null, m, null));
        }
        list.setFocus((current / 30) % 48);
        WatchUi.pushView(list, new DayburnTimeDelegate(item, key), WatchUi.SLIDE_LEFT);
    }
}

// Picking a time from the list saves it and goes back to the main menu.
class DayburnTimeDelegate extends WatchUi.Menu2InputDelegate {
    private var _parent as WatchUi.MenuItem;
    private var _key as String;

    function initialize(parent as WatchUi.MenuItem, key as String) {
        Menu2InputDelegate.initialize();
        _parent = parent;
        _key = key;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id instanceof Number) {
            Application.Properties.setValue(_key, id);
            _parent.setSubLabel(dayburnTimeLabel(id));
        }
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}

// Picking a choice (theme, glitch strength) saves it and goes back to the main menu.
class DayburnChoiceDelegate extends WatchUi.Menu2InputDelegate {
    private var _parent as WatchUi.MenuItem;
    private var _key as String;
    private var _names as Array<String>;

    function initialize(parent as WatchUi.MenuItem, key as String, names as Array<String>) {
        Menu2InputDelegate.initialize();
        _parent = parent;
        _key = key;
        _names = names;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id instanceof Number) {
            Application.Properties.setValue(_key, id);
            _parent.setSubLabel(_names[id]);
        }
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
