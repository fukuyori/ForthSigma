1493（セル1つの局所変数の専用命令・ゼロ埋めと登録確認の省略）の速さを確かめる一式。Linux（WSL 可）の x86_64 用。
  bin/base   61afaf7（1493 の前）の製品ビルド
  bin/new    1493 の製品ビルド
実行: ForthSigma のチェックアウトの中で  bash .work/vm-speed/1493/bundle/run.sh
      （約3〜5分。ほかのアプリを止める。CPU 2 に固定）
      Arduboy の固定負荷は emu/roms/ArduboyCollection/Arcade/1943/1943.hex がある場合だけ測る。
結果: 最後に表示される表（table.txt にも保存）。new/base の列を見る（new/base(all) は 0 のままでよい）。
