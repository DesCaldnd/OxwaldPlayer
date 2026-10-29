/// Small realistic samples of the API responses (recorded shape, trimmed).
library;

const mbArtistSearch = '''
{"created":"2026-10-29T10:00:00.000Z","count":2,"offset":0,"artists":[
 {"id":"11111111-1111-1111-1111-111111111111","type":"Group","score":100,"name":"Тихий Порт","country":"RU"},
 {"id":"22222222-2222-2222-2222-222222222222","type":"Person","score":62,"name":"Port Quiet"}]}
''';

const mbReleaseGroups = '''
{"release-group-count":6,"release-group-offset":0,"release-groups":[
 {"id":"rg-1","title":"Окалина","primary-type":"Album","secondary-types":[],"first-release-date":"2020-05-17"},
 {"id":"rg-2","title":"Пыль","primary-type":"Single","secondary-types":[],"first-release-date":"2026-09-01"},
 {"id":"rg-3","title":"Depo","primary-type":"Album","secondary-types":[],"first-release-date":"2017"},
 {"id":"rg-4","title":"Live at Home","primary-type":"Album","secondary-types":["Live"],"first-release-date":"2019-01-01"},
 {"id":"rg-5","title":"Дым","primary-type":"Album","secondary-types":[],"first-release-date":"2012-03"},
 {"id":"rg-6","title":"Broken"}]}
''';

const lbSimilar = '''
[{"artist_mbid":"11111111-1111-1111-1111-111111111111","name":"Тихий Порт","comment":"","type":"Group","gender":null,"score":1000},
 {"artist_mbid":"33333333-3333-3333-3333-333333333333","name":"Серый Шёлк","comment":"","type":"Group","gender":null,"score":800},
 {"artist_mbid":"44444444-4444-4444-4444-444444444444","name":"Дальние Огни","comment":"","type":"Group","gender":null,"score":400},
 {"name":"No id","score":3}]
''';

const jamendoTracks = '''
{"headers":{"status":"success","code":0,"results_count":3},"results":[
 {"id":"1001","name":"Береговая линия","duration":201,"artist_id":"7","artist_name":"Солёный Ветер","album_name":"Берег",
  "album_id":"55","releasedate":"2024-04-01","license_ccurl":"http://creativecommons.org/licenses/by-sa/3.0/",
  "audiodownload":"https://prod-1.storage.jamendo.com/download/track/1001/mp32/","audiodownload_allowed":true,
  "image":"https://usercontent.jamendo.com/?type=album&id=55&width=300"},
 {"id":"1002","name":"Закрыто","artist_name":"Солёный Ветер","license_ccurl":"http://creativecommons.org/licenses/by/3.0/",
  "audiodownload":"https://x/1002","audiodownload_allowed":false},
 {"id":"1003","name":"Без лицензии","artist_name":"Солёный Ветер","license_ccurl":"",
  "audiodownload":"https://x/1003","audiodownload_allowed":true},
 {"name":"no id"}]}
''';

const jamendoAlbums = '''
{"headers":{"status":"success"},"results":[
 {"id":"55","name":"Берег","releasedate":"2024-04-01","artist_id":"7","artist_name":"Солёный Ветер",
  "image":"https://img/55.jpg","zip_allowed":true,"tracks":[
  {"id":"1001","position":"1","name":"Береговая линия","license_ccurl":"http://creativecommons.org/licenses/by-sa/3.0/",
   "audiodownload":"https://dl/1001","audiodownload_allowed":true},
  {"id":"1004","position":"2","name":"Отлив","license_ccurl":"http://creativecommons.org/licenses/by-sa/3.0/",
   "audiodownload":"https://dl/1004","audiodownload_allowed":true}]},
 {"id":"56","name":"Платный","artist_name":"Солёный Ветер","tracks":[
  {"id":"2001","position":1,"name":"One","license_ccurl":"http://creativecommons.org/licenses/by-sa/3.0/",
   "audiodownload":"https://dl/2001","audiodownload_allowed":true},
  {"id":"2002","position":2,"name":"Two","license_ccurl":"","audiodownload":"https://dl/2002","audiodownload_allowed":true}]},
 {"id":"57","name":"Пустой","artist_name":"Солёный Ветер","tracks":[]},
 {"name":"broken"}]}
''';

const iaSearch = '''
{"responseHeader":{"status":0},"response":{"numFound":2,"start":0,"docs":[
 {"identifier":"polyn-temny-les","title":"Тёмный лес, светлый дым","creator":"Нетлейбл Полынь",
  "licenseurl":"https://creativecommons.org/licenses/by-nc/4.0/","year":"2023"},
 {"identifier":"proprietary","title":["Closed"],"creator":["X"],"licenseurl":"http://example.com/eula"},
 {"title":"no identifier"}]}}
''';

const iaMetadata = '''
{"d1":"ia800000.us.archive.org","files":[
 {"name":"cover.jpg","format":"JPEG","source":"original"},
 {"name":"02 - Second.mp3","format":"VBR MP3","title":"Second","track":"2","source":"derivative"},
 {"name":"01 - First.mp3","format":"VBR MP3","track":"1","source":"derivative"},
 {"name":"extra.mp3","format":"VBR MP3","source":"derivative"},
 {"name":"x_meta.mp3","format":"VBR MP3","source":"metadata"},
 {"name":"song.ogg","format":"Ogg Vorbis"}]}
''';
