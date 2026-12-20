import httpx
import pytest
from fastapi import HTTPException

from app.services import forecast as weather_mod
from app.engine.scorer import Scorer
from app.engine.weather import Weather
from app.main import app
from app.models import Category as C
from tests.conftest import seed
from tests.factories import item, wardrobe


def test_target_bands_get_warmer_as_it_gets_colder():
    temps = [32, 24, 18, 10, 3, -5]
    lows = [Weather(t).target[0] for t in temps]
    assert lows == sorted(lows) and lows[0] < lows[-1]


def test_factor_prefers_matching_warmth():
    tee = item("tee", C.top, warmth=1)
    puffer = item("puffer", C.outerwear, warmth=5)
    quarter = item("qz", C.layer, warmth=3)
    hot, cold = Weather(32), Weather(-3)
    assert hot.factor([tee]) > hot.factor([tee, quarter, puffer])
    assert cold.factor([tee, quarter, puffer]) > cold.factor([tee])


def test_rain_penalises_missing_outerwear_when_cool():
    tee, coat = item("tee", C.top, warmth=3), item("coat", C.outerwear, warmth=3)
    assert Weather(12, 80).factor([tee]) < Weather(12, 0).factor([tee])


def test_scorer_picks_warmer_outfits_in_cold():
    w = wardrobe()
    cold = Scorer(w, Weather(-2)).generate([], count=1)[0]
    hot = Scorer(w, Weather(33)).generate([], count=1)[0]
    assert Weather(0).outfit_warmth(cold.items) > Weather(0).outfit_warmth(hot.items)


def test_endpoint_with_manual_temp(client, use_llm):
    use_llm(None)
    seed(client, wardrobe())
    r = client.post("/outfits/weather", json={"temp_c": 2, "count": 2})
    body = r.json()
    assert r.status_code == 200 and body["weather"]["summary"].startswith("2C, cold")
    assert body["weather"]["target_warmth"] == [8, 11] and len(body["outfits"]) == 2


def test_endpoint_fetches_by_location(client, use_llm):
    use_llm(None)
    seed(client, wardrobe())
    app.dependency_overrides[weather_mod.get_weather_fetcher] = lambda: (lambda lat, lon: Weather(30, 10))
    r = client.post("/outfits/weather", json={"lat": 51.5, "lon": -0.1})
    assert r.json()["weather"]["temp_c"] == 30


def test_endpoint_needs_location_or_temp(client):
    assert client.post("/outfits/weather", json={}).status_code == 422


def test_fetch_parses_open_meteo():
    payload = {"current": {"apparent_temperature": 7.4, "wind_speed_10m": 12.0}, "hourly": {"precipitation_probability": [10, 70, 20]}}
    client = httpx.Client(transport=httpx.MockTransport(lambda req: httpx.Response(200, json=payload)))
    w = weather_mod.fetch(1.0, 2.0, client)
    assert w.temp_c == 7.4 and w.rain_chance == 70


def test_fetch_failure_is_502():
    client = httpx.Client(transport=httpx.MockTransport(lambda req: httpx.Response(500)))
    with pytest.raises(HTTPException) as e:
        weather_mod.fetch(1.0, 2.0, client)
    assert e.value.status_code == 502
