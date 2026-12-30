# Changelog

## [1.0.3](https://github.com/nullplatform/services-gcp-pub-sub/compare/v1.0.2...v1.0.3) (2026-12-30)


### Bug Fixes

* let an imported topic's service be deleted ([85a8aac](https://github.com/nullplatform/services-gcp-pub-sub/commit/85a8aac1306e8e663e0919f70fd9816b810fe17d))
* let the worker create subscriptions with a dead-letter topic ([7e6c88c](https://github.com/nullplatform/services-gcp-pub-sub/commit/7e6c88c1cfafc8b26b2cab276e2260875d6a2629))
* let the worker create subscriptions with a dead-letter topic ([8a8e56a](https://github.com/nullplatform/services-gcp-pub-sub/commit/8a8e56a108ee7611a3eeddc3f7796b616141fe40))

## [1.0.2](https://github.com/nullplatform/services-gcp-pub-sub/compare/v1.0.1...v1.0.2) (2026-12-21)


### Bug Fixes

* **deps:** bump nullplatform/scopes/worker-bridge from 2.0.9 to 2.0.10 ([#8](https://github.com/nullplatform/services-gcp-pub-sub/issues/8)) ([3581569](https://github.com/nullplatform/services-gcp-pub-sub/commit/3581569b09947295de68582c45290c186d56b1ed))

## [1.0.1](https://github.com/nullplatform/services-gcp-pub-sub/compare/v1.0.0...v1.0.1) (2026-12-16)


### Bug Fixes

* **deps:** bump nullplatform/scopes/worker-bridge from 2.0.7 to 2.0.9 ([#2](https://github.com/nullplatform/services-gcp-pub-sub/issues/2)) ([beeb7f2](https://github.com/nullplatform/services-gcp-pub-sub/commit/beeb7f2eea89821aa4a2409870ddb5a273c76552))
* **deps:** update dependency opentofu/opentofu to v1.13.11 ([#4](https://github.com/nullplatform/services-gcp-pub-sub/issues/4)) ([c1fabc5](https://github.com/nullplatform/services-gcp-pub-sub/commit/c1fabc57c6213b3c5981691b2747e6f57893baba))

## 1.0.0 (2026-12-15)


### Features

* add GCP Pub/Sub topic service with publish and subscribe links ([e8543b8](https://github.com/nullplatform/services-gcp-pub-sub/commit/e8543b88dd955fbd389cd7cdb939f5e6c518cd1d))
* add GCP Pub/Sub topic service with publish and subscribe links ([6a0379d](https://github.com/nullplatform/services-gcp-pub-sub/commit/6a0379db04bf6cf736ea727bbb9878f2097d151a))
* import topics of the platform's project labeled nullplatform-importable=true ([74c6a6b](https://github.com/nullplatform/services-gcp-pub-sub/commit/74c6a6b8defb6118de41ec2601c277745581f073))


### Bug Fixes

* **ci:** publish the image as agent-plugins/services/gcp-pub-sub ([3098c9f](https://github.com/nullplatform/services-gcp-pub-sub/commit/3098c9f67ad72f9d29c54bf08dd12aca9cf9c3d5))
* keep importable_topics authoritative over the import label ([3ea0c70](https://github.com/nullplatform/services-gcp-pub-sub/commit/3ea0c70238641382d7d3b1ab4d86c393e89e81d1))
* let a service be created in import mode ([74e8b0a](https://github.com/nullplatform/services-gcp-pub-sub/commit/74e8b0aefd7716cabbe40b1b3ba34aa35a992f13))
* skip empty subscription attributes on publish-only links ([7475bba](https://github.com/nullplatform/services-gcp-pub-sub/commit/7475bba4376dae35590d853e2489b81966f00c5b))

## Changelog
