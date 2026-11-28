pragma Singleton
import QtQuick
import Quickshell
import qs.services
import Caelestia.Config

// The Smart Weather style's weather: mapped dynamically to Caelestia's Weather service
// (providing live observations, 5-day daily forecast, and hourly trends).
Singleton {
    id: root

    readonly property bool hasLiveData: Weather.cc !== null && Weather.cc !== undefined
    readonly property bool hasForecast: Weather.forecast !== null && Weather.forecast !== undefined && Weather.forecast.length > 0
    readonly property bool offline: !hasLiveData && !hasForecast

    readonly property string unit: (typeof GlobalConfig !== "undefined" && GlobalConfig.services && GlobalConfig.services.weatherUnits) ? GlobalConfig.services.weatherUnits : "celsius"
    readonly property string unitSym: (unit === "fahrenheit" || unit === "imperial") ? "°F" : "°C"
    readonly property string windUnit: (unit === "fahrenheit" || unit === "imperial") ? "mph" : "km/h"
    readonly property string cityName: (Weather.city && Weather.city !== "Unknown") ? Weather.city : "Kolkata"

    function toTemp(c) {
        if (c === undefined || c === null || isNaN(Number(c))) return 0;
        const num = Number(c);
        return (root.unit === "fahrenheit" || root.unit === "imperial") ? Math.round(num * 9 / 5 + 32) : Math.round(num);
    }

    readonly property real currentTemp: {
        if (hasLiveData) return toTemp(Weather.cc.tempC);
        if (hasForecast) return toTemp(Weather.forecast[0].maxTempC);
        return 24;
    }
    readonly property int currentCode: hasLiveData ? Number(Weather.cc.weatherCode ?? 0) : (hasForecast ? Number(Weather.forecast[0].weatherCode ?? 0) : 0)

    readonly property var forecast: {
        const out = [];
        const fList = Weather.forecast;
        const count = fList && fList.length > 0 ? Math.min(5, fList.length) : 0;

        if (count === 0) {
            // Provide clean fallback 5-day skeleton with all 8 hours (dawn to night)
            for (let i = 0; i < 5; i++) {
                const dayDate = new Date();
                dayDate.setDate(dayDate.getDate() + i);
                const hrs = [0, 3, 6, 9, 12, 15, 18, 21].map(hr => ({
                    time: (hr < 10 ? "0" + hr : "" + hr) + ":00",
                    hour: hr,
                    temp: 22 + (hr >= 12 && hr <= 15 ? 5 : (hr < 6 ? -3 : 0)),
                    icon: (hr >= 6 && hr <= 18) ? "clear_day" : "bedtime",
                    cond: "clear"
                }));
                out.push({
                    day: i === 0 ? "Today" : (i === 1 ? "Tomorrow" : Qt.formatDate(dayDate, "ddd")),
                    day_full: i === 0 ? "Today" : (i === 1 ? "Tomorrow" : Qt.formatDate(dayDate, "dddd")),
                    date: Qt.formatDate(dayDate, "yyyy/MM/dd"),
                    max: 27,
                    min: 19,
                    feels_like: 26,
                    wind: 8,
                    humidity: 55,
                    pop: 10,
                    sunrise: "05:48",
                    sunset: "17:15",
                    desc: "Clear sky",
                    code: 0,
                    icon: "clear_day",
                    hourly: hrs
                });
            }
            return out;
        }

        for (let i = 0; i < count; i++) {
            const f = fList[i];
            const maxVal = toTemp(f.maxTempC);
            const minVal = toTemp(f.minTempC);
            const feelsVal = (i === 0 && hasLiveData) ? toTemp(Weather.cc.feelsLikeC) : maxVal;

            let hrs = [];
            const rawHourly = (f.hourly && (Array.isArray(f.hourly) || f.hourly.length !== undefined)) ? f.hourly : [];

            if (rawHourly.length >= 24) {
                // 8 slots covering the full 24-hour cycle:
                // 00:00 (Midnight), 03:00 (Night), 06:00 (Dawn), 09:00 (Morning),
                // 12:00 (Noon), 15:00 (Afternoon), 18:00 (Sunset), 21:00 (Evening)
                const hourSteps = [0, 3, 6, 9, 12, 15, 18, 21];
                for (let s = 0; s < hourSteps.length; s++) {
                    const stepH = hourSteps[s];
                    let entry = null;
                    for (let k = 0; k < rawHourly.length; k++) {
                        if (rawHourly[k].hour === stepH) {
                            entry = rawHourly[k];
                            break;
                        }
                    }
                    if (!entry && rawHourly[stepH]) entry = rawHourly[stepH];

                    if (entry) {
                        hrs.push({
                            time: (stepH < 10 ? "0" + stepH : "" + stepH) + ":00",
                            hour: stepH,
                            temp: toTemp(entry.tempC),
                            icon: entry.icon || "",
                            cond: conditionFromCode(entry.weatherCode)
                        });
                    }
                }
            } else if (rawHourly.length > 0) {
                for (let k = 0; k < Math.min(8, rawHourly.length); k++) {
                    const h = rawHourly[k];
                    hrs.push({
                        time: (h.hour < 10 ? "0" + h.hour : "" + h.hour) + ":00",
                        hour: h.hour,
                        temp: toTemp(h.tempC),
                        icon: h.icon || "",
                        cond: conditionFromCode(h.weatherCode)
                    });
                }
            }

            const now = (i === 0 && hasLiveData);
            const rawDate = f.date ? new Date(f.date) : new Date();
            const dayName = i === 0 ? "Today" : (i === 1 ? "Tomorrow" : Qt.formatDate(rawDate, "ddd"));
            const dayFullName = i === 0 ? "Today" : (i === 1 ? "Tomorrow" : Qt.formatDate(rawDate, "dddd"));
            const dayCode = now ? currentCode : (f.weatherCode !== undefined ? Number(f.weatherCode) : 0);
            const cond = conditionFromCode(dayCode);

            if (hrs.length === 0) {
                const sampleHours = [0, 3, 6, 9, 12, 15, 18, 21];
                const dayRange = Math.max(2, maxVal - minVal);
                hrs = sampleHours.map(hr => {
                    const factor = (hr >= 6 && hr <= 18)
                        ? Math.sin((hr - 6) / 12 * Math.PI)
                        : -0.2 * Math.sin(((hr + 6) % 24) / 12 * Math.PI);
                    const t = Math.round(minVal + Math.max(0, factor) * dayRange);
                    return {
                        time: (hr < 10 ? "0" + hr : "" + hr) + ":00",
                        hour: hr,
                        temp: t,
                        icon: (hr >= 6 && hr <= 18) ? (f.icon || "clear_day") : "bedtime",
                        cond: cond
                    };
                });
            }

            out.push({
                day: dayName,
                day_full: dayFullName,
                date: f.date || "",
                max: maxVal,
                min: minVal,
                feels_like: feelsVal,
                wind: Number(Math.round(f.windSpeed || (now ? Weather.cc.windSpeed : 8))),
                humidity: Number(Math.round(now ? Weather.cc.humidity : (f.humidity || 55))),
                pop: Number(f.precipChance || f.precipitationProbability || 0),
                sunrise: formatTimeShort(now ? Weather.cc.sunrise : f.sunrise),
                sunset: formatTimeShort(now ? Weather.cc.sunset : f.sunset),
                desc: conditionLabel(cond),
                code: dayCode,
                icon: f.icon || "",
                hourly: hrs
            });
        }
        return out;
    }

    function conditionFromCode(code) {
        if (code !== null && code !== undefined && !isNaN(Number(code))) {
            const c = Number(code);
            if (c === 0) return "clear";
            if (c === 1 || c === 2) return "cloudy";
            if (c === 3) return "overcast";
            if (c === 45 || c === 48) return "mist";
            if ((c >= 51 && c <= 57) || (c >= 61 && c <= 67) || (c >= 80 && c <= 82)) return "rain";
            if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "snow";
            if (c >= 95) return "storm";
            return "clear";
        }
        return "clear";
    }

    function conditionLabel(cond) {
        return ({
            clear: "Clear sky",
            cloudy: "Partly cloudy",
            overcast: "Overcast",
            mist: "Atmospheric mist",
            rain: "Rain showers",
            snow: "Snowfall",
            storm: "Thunderstorm"
        })[cond] || "Clear sky";
    }

    function formatTimeShort(raw) {
        if (!raw) return "--:--";
        const m = String(raw).match(/(\d{1,2}:\d{2})/);
        return m ? m[1] : String(raw);
    }

    function parseHourFloat(raw, fallbackHour) {
        if (!raw) return fallbackHour;
        const m = String(raw).match(/(\d{1,2}):(\d{2})/);
        return m ? Number(m[1]) + Number(m[2]) / 60 : fallbackHour;
    }
}
