// The screen. Right now it is the bare starter: a black background and the time.
// Later phases replace this with the full Night City OS design.
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

class NightCityView extends WatchUi.WatchFace {
    function initialize() {
        WatchFace.initialize();
    }

    // Called every time the watch wants a fresh picture (once a minute, or once a second when raised).
    function onUpdate(dc as Graphics.Dc) as Void {
        // Fill the screen black.
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Read the clock and format it as HH:MM.
        var clock = System.getClockTime();
        var timeText = Lang.format("$1$:$2$", [clock.hour.format("%02d"), clock.min.format("%02d")]);

        // Draw the time in the middle of the screen, in white.
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dc.getWidth() / 2, dc.getHeight() / 2, Graphics.FONT_NUMBER_HOT, timeText,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
