# Play AI pack modules

The Android app bundle (AAB) carries the on-device models as Play asset packs. `android/settings.gradle.kts` includes one Gradle module per pack (`playAiPackModules`):

- `thestageai_models_vad`
- `thestageai_models_wake_word`
- `thestageai_models_speaker_id`
- `thestageai_models_whisper`
- `thestageai_models_smart_turn`
- `thestageai_models_phonon`
- `thestageai_models_nemotron_diarization`
- `thestageai_models_lfm_vl`
- `thestageai_models_mobile_clip`
- `thestageai_models_embedding_gemma`

The pack contents are large and are not in git. This folder holds one symlink per module, pointing at a local folder of staged packs. If a module is missing, the Gradle build stops with "Play AI pack missing".

## Set up the links

Point `V` at your local folder of staged pack versions, then link each module to the version folder that holds its current bytes:

```bash
cd android/ai_packs
V=/path/to/Noa-Android/versions
for m in thestageai_models_vad thestageai_models_speaker_id thestageai_models_smart_turn; do
  ln -sfn "$V/v2/play_assets/$m" "$m"
done
ln -sfn "$V/v3/play_assets/thestageai_models_lfm_vl" thestageai_models_lfm_vl
ln -sfn "$V/v4/play_assets/thestageai_models_embedding_gemma" thestageai_models_embedding_gemma
for m in thestageai_models_whisper thestageai_models_phonon thestageai_models_wake_word \
  thestageai_models_nemotron_diarization; do
  ln -sfn "$V/v5/play_assets/$m" "$m"
done
ln -sfn "$V/v6/play_assets/thestageai_models_mobile_clip" thestageai_models_mobile_clip
```

Instead of the links, `play.assets.dir=<folder>` in `android/local.properties` points every module at one folder, which must then contain **all** the modules above.

## How a pack is laid out

- The bytes in a pack must equal the model pin the TheStage Android SDK expects (`ModelRevisions.json` in the SDK checkout); check the sha256 when you stage a new one.
- A pack either has one `engines.zip` for every supported Snapdragon (the `hexrt` bundle), or one `#group_<name>` folder per device group.
- The device groups are in `android/app/device_targeting_config.xml` (`sm8550`, `sm8650`, `sm8750`, `sm8850`, `tensor_g5`). A phone in a group does not receive `#group_other`, so every pack with `#group_` folders needs a folder for each group.
- Each pack has a release tag in `PlayAiPackSettings` (`lib/features/ai_models/models/play_ai_pack_settings.dart`, `releaseTagFor`). Change a pack's tag only when its bytes change, so phones download only the packs that changed.
- If Play has not delivered a pack, or `startModel` stalls, the SDK fetches the same pin from Hugging Face once (`aipack_fallback_repo`, `PlayAiPackSettings.hfRepoFor`).

Pocket TTS (the non-English voices) has no pack: the app downloads the chosen language from Hugging Face.

More: [`docs/ON_DEVICE_AI.md`](../../docs/ON_DEVICE_AI.md).
