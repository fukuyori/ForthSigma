1492 の本実装（変数・VALUE の直接命令と @ ! +! の融合）の速さを確かめる一式。Linux（WSL 可）の x86_64 用。
  bin/base   42c38dd（1492 の前）の製品ビルド
  bin/full   abb589d（1492 の本実装）の製品ビルド
実行: ForthSigma のチェックアウトの中で  bash .work/vm-speed/1492-linux/full-bundle/run.sh
      （約3〜5分。ほかのアプリを止める。CPU 2 に固定）
      Arduboy の固定負荷は emu/roms/ArduboyCollection/Arcade/1943/1943.hex がある場合だけ測る。
結果: 最後に表示される表（table.txt にも保存）。表を貼ればよい。
