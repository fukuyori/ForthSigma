# 1488：遊ぶための部分（セーブ、窓、音、起動）

## 1685 ゲームのセーブ（`save.fs`）

- `AB@SAVE-ATTACH ( addr u -- )` が、読み込んだ ROM の実パスから `.eep`・`.eep.tmp`・`.eep.bak` の名前を作り、1024 byte を EEPROM へ読む。ファイルがなければ FF。`AB-LOAD` は結びつきを外し、disk に触れない。
- `AB-SAVE-EEPROM` は、変更がある時だけ、disk の内容が前に読み書きしたものと同じかを確かめてから書く（tmp → 古い eep を bak へ → tmp を eep へ → bak を消す）。`AB@SAVE-FINISH` は正常終了用で、書込み中の1 byte を CPU を動かさずに終えてから保存する。
- 失敗の後のやり直しは、残っている完全な tmp を先に eep にしてから、新しい内容を書く。tmp・bak は、自分が書いた内容のままの時だけ扱う。ほかの内容なら触らずにエラーにする。
- エラーは `ARDUBOY error phase=eeprom code=... file="..." tmp="..." bak="..."` の1行。tmp と bak は、ある時だけ出る。
- 仕様との違い：bak を消せなかった時は、新しいセーブは既に入っているので dirty を消す。消せていないことは別に覚え、次の `AB-SAVE-EEPROM` と正常終了でもう一度消し、だめなら再びエラーにする。
- codex のレビュー2回。1回目の3件は直した。2回目の1件（close が2回続けて失敗した時に handle を失う）は直さない。Sigma の close がファイルを開いたまま失敗するのは、管理された writer・reader を持つ場合（pipe など）だけで、普通のファイルの読み書きでは使われないため。1回のやり直しは入れてある。
- 試験：`tests/test-save.fs`。全体は native・`--no-native-code` とも passed 76133313 failed 0。
