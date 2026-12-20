import httpx
from fastapi import HTTPException

from app.engine.weather import Weather

URL = "https://api.open-meteo.com/v1/forecast"


def fetch(lat: float, lon: float, client: httpx.Client | None = None) -> Weather:
    params = {"latitude": lat, "longitude": lon, "current": "apparent_temperature,wind_speed_10m",
              "hourly": "precipitation_probability", "forecast_days": 1, "timezone": "auto"}
    own = client is None
    client = client or httpx.Client(timeout=5)
    try:
        r = client.get(URL, params=params)
        r.raise_for_status()
        data = r.json()
        rain = max((data.get("hourly", {}).get("precipitation_probability") or [0])[:12] or [0])
        cur = data["current"]
        return Weather(temp_c=float(cur["apparent_temperature"]), rain_chance=int(rain), wind_kmh=float(cur.get("wind_speed_10m", 0)))
    except (httpx.HTTPError, KeyError, ValueError):
        raise HTTPException(502, "weather unavailable")
    finally:
        if own:
            client.close()


def get_weather_fetcher():
    return fetch
