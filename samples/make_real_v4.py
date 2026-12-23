#!/usr/bin/env python3
"""Builds samples/real-v4.ndjson, a sample in the iOS 26 App Privacy Report (v4) export format.

Line shapes follow a real export: access records come as intervalBegin/intervalEnd pairs with the
same identifier, network records carry bundleID at the top level, "domain" can be a bare IPv6 or
IPv4 address, domainType 1 marks tracking domains, domainClassification 2 marks IP addresses, and
timestamps carry a -07:00 offset with milliseconds. Lines are written out of time order.
"""
import json
import os
import random
import uuid

random.seed(42)

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "real-v4.ndjson")

APPS = [
    "com.apple.mobileslideshow", "com.apple.camera", "com.apple.MobileSMS", "com.apple.mobilesafari",
    "com.apple.mobilemail", "com.apple.Maps", "com.apple.Preferences", "com.apple.Music",
    "com.apple.weather", "com.apple.findmy", "com.apple.shortcuts", "com.apple.reminders",
    "com.apple.Health", "com.apple.news", "com.apple.podcasts", "com.apple.DocumentsApp",
    "com.apple.AppStore", "com.apple.Passbook", "com.apple.springboard", "com.apple.TV",
    "com.apple.books", "com.apple.facetime", "com.facebook.Messenger", "com.facebook.Facebook",
    "com.burbn.instagram", "com.zhiliaoapp.musically", "com.google.ios.youtube", "com.google.Gmail",
    "com.google.Maps", "com.spotify.client", "net.whatsapp.WhatsApp", "com.reddit.Reddit",
    "com.openai.chat", "com.webrap.foldersync", "com.webrap.kisskh", "ph.telegra.Telegraph",
    "com.amazon.Amazon",
]

ACCESS_CATEGORIES = ["photos", "camera", "microphone", "location", "contacts"]

SITES = [
    "github.com", "instagram.com", "facebook.com", "graph.facebook.com", "messenger.com",
    "doubleclick.net", "google.com", "googleapis.com", "gstatic.com", "googletagmanager.com",
    "google-analytics.com", "youtube.com", "ytimg.com", "tiktok.com", "tiktokcdn.com",
    "byteoversea.com", "spotify.com", "scdn.co", "whatsapp.net", "whatsapp.com", "reddit.com",
    "redd.it", "openai.com", "oaistatic.com", "oaiusercontent.com", "apple.com", "icloud.com",
    "mzstatic.com", "cdn-apple.com", "amazonaws.com", "cloudfront.net", "cloudflare.com",
    "sentry.io", "appsflyer.com", "adjust.com", "app-measurement.com", "crashlytics.com",
    "firebaseio.com", "braze.com", "onesignal.com", "kisskh.co", "telegram.org", "amazon.com",
]

IP_DOMAINS = [
    "2a03:2880:f36e:80:face:b00c:0:3",
    "2605:a601:f1ff:0:face:b00c:0:a7",
    "2001:4860:4860::8888",
    "2606:4700:4700::1111",
    "17.253.144.10",
    "142.250.72.14",
    "157.240.22.35",
    "104.16.132.229",
]

TRACKER_HINTS = [
    "doubleclick", "googletagmanager", "google-analytics", "app-measurement", "appsflyer",
    "adjust", "crashlytics", "braze", "onesignal", "graph.facebook", "sentry", "firebaseio",
]


def is_tracker(domain):
    return any(hint in domain for hint in TRACKER_HINTS)


def subdomains(site):
    return [site, "www." + site, "api." + site, "cdn." + site]


DOMAINS = []
for site in SITES:
    for host in subdomains(site):
        DOMAINS.append(host)

SITE_POOL = [site for site in SITES if not is_tracker(site)]


def stamp(day, hour, minute, second, ms):
    return "2026-12-%02dT%02d:%02d:%02d.%03d-07:00" % (day, hour, minute, second, ms)


def random_stamp(days=(20, 21, 22, 23)):
    day = random.choice(days)
    hour = random.randint(0, 23) if day != 23 else random.randint(0, 1)
    return stamp(day, hour, random.randint(0, 59), random.randint(0, 59), random.randint(0, 999))


lines = []

# Fixed lines copied from the real iOS 26 export.
lines.append('{"accessCount":0,"accessor":{"identifier":"com.apple.mobileslideshow","identifierType":"bundleID"},"category":"photos","identifier":"C11E2300-0C4B-4693-A957-E5CA68CCFDE8","kind":"intervalBegin","timeStamp":"2026-12-20T16:12:36.869-07:00","type":"access"}')
lines.append('{"accessCount":0,"accessor":{"identifier":"com.apple.camera","identifierType":"bundleID"},"category":"location","identifier":"B44230D9-AFCF-4B95-9E36-0D6883EAE7FD","kind":"intervalBegin","timeStamp":"2026-12-20T16:12:40.100-07:00","type":"access"}')
lines.append('{"accessCount":0,"accessor":{"identifier":"com.apple.camera","identifierType":"bundleID"},"category":"location","identifier":"B44230D9-AFCF-4B95-9E36-0D6883EAE7FD","kind":"intervalEnd","timeStamp":"2026-12-20T16:17:48.080-07:00","type":"access"}')
lines.append('{"timeStamp":"2026-12-22T23:06:16.313-07:00","initiatedType":"AppInitiated","context":"","domain":"api.github.com","contextVerificationType":0,"type":"networkActivity","domainType":2,"firstTimeStamp":"2026-12-20T17:25:25.657-07:00","bundleID":"com.webrap.foldersync","domainOwner":"","hits":17,"domainClassification":1}')
lines.append('{"timeStamp":"2026-12-20T18:21:12.542-07:00","initiatedType":"AppInitiated","context":"kisskh.co","domain":"g.doubleclick.net","contextVerificationType":2,"type":"networkActivity","domainType":1,"firstTimeStamp":"2026-12-20T18:21:12.542-07:00","bundleID":"com.webrap.kisskh","domainOwner":"Google LLC","hits":1,"domainClassification":1}')
lines.append('{"timeStamp":"2026-12-22T20:08:49.525-07:00","initiatedType":"NonAppInitiated","context":"","domain":"2a03:2880:f36e:80:face:b00c:0:3","contextVerificationType":0,"type":"networkActivity","domainType":2,"firstTimeStamp":"2026-12-21T09:11:17.273-07:00","bundleID":"com.facebook.Messenger","domainOwner":"","hits":31,"domainClassification":2}')

# Sensor and permission accesses: two lines per access, same identifier.
for _ in range(55):
    app = random.choice(APPS)
    category = random.choice(ACCESS_CATEGORIES)
    ident = str(uuid.uuid4()).upper()
    begin = random_stamp()
    end = random_stamp()
    lines.append(json.dumps({"accessCount": 0, "accessor": {"identifier": app, "identifierType": "bundleID"}, "category": category, "identifier": ident, "kind": "intervalBegin", "timeStamp": begin, "type": "access"}, separators=(",", ":")))
    lines.append(json.dumps({"accessCount": 0, "accessor": {"identifier": app, "identifierType": "bundleID"}, "category": category, "identifier": ident, "kind": "intervalEnd", "timeStamp": end, "type": "access"}, separators=(",", ":")))

# Network activity.
first_seen = {}
for _ in range(230):
    app = random.choice(APPS)
    if random.random() < 0.08:
        domain = random.choice(IP_DOMAINS)
    else:
        domain = random.choice(DOMAINS)
    is_ip = domain in IP_DOMAINS
    tracker = is_tracker(domain)
    ts = random_stamp()
    key = (app, domain)
    if key not in first_seen:
        first_seen[key] = ts
    first = min(first_seen[key], ts)
    hits = random.randint(1, 60)
    initiated = "NonAppInitiated" if random.random() < 0.15 else "AppInitiated"
    context = random.choice(SITE_POOL) if (tracker and random.random() < 0.5) else ""
    owner = "Google LLC" if tracker else ""
    record = {
        "timeStamp": ts,
        "initiatedType": initiated,
        "context": context,
        "domain": domain,
        "contextVerificationType": 2 if context else 0,
        "type": "networkActivity",
        "domainType": 1 if tracker else 2,
        "firstTimeStamp": first,
        "bundleID": app,
        "domainOwner": owner,
        "hits": hits,
        "domainClassification": 2 if is_ip else 1,
    }
    lines.append(json.dumps(record, separators=(",", ":")))

# Lines the parser must tolerate: an unknown record type and a malformed line.
lines.append('{"timeStamp":"2026-12-21T10:00:00.000-07:00","type":"deviceActivity","detail":"unknown record type"}')
lines.append('{"timeStamp":"2026-12-21T10:00:01.000-07:00","type":"appActivity","event":"foreground","bundleID":"com.apple.mobilesafari"}')
lines.append('{this line is not valid json')

random.shuffle(lines)

with open(OUT, "w", encoding="utf-8") as handle:
    handle.write("\n".join(lines) + "\n")

print("wrote", OUT, os.path.getsize(OUT), "bytes,", len(lines), "lines")
