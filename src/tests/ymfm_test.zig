const std = @import("std");
const k = @import("../core/words_ymfm.zig");
extern fn sigma_ymfm_create(u32, u32, u32, u32) ?*anyopaque;
extern fn sigma_ymfm_destroy(*anyopaque) void;
extern fn sigma_ymfm_reset(*anyopaque) void;
const t = std.testing;
const writes = [_][3]u64{
    .{ 0, 48, 1 },
    .{ 0, 64, 0 },
    .{ 0, 80, 31 },
    .{ 0, 96, 0 },
    .{ 0, 112, 0 },
    .{ 0, 128, 15 },
    .{ 0, 52, 1 },
    .{ 0, 68, 0 },
    .{ 0, 84, 31 },
    .{ 0, 100, 0 },
    .{ 0, 116, 0 },
    .{ 0, 132, 15 },
    .{ 0, 56, 1 },
    .{ 0, 72, 0 },
    .{ 0, 88, 31 },
    .{ 0, 104, 0 },
    .{ 0, 120, 0 },
    .{ 0, 136, 15 },
    .{ 0, 60, 1 },
    .{ 0, 76, 0 },
    .{ 0, 92, 31 },
    .{ 0, 108, 0 },
    .{ 0, 124, 0 },
    .{ 0, 140, 15 },
    .{ 0, 176, 7 },
    .{ 0, 164, 34 },
    .{ 0, 160, 105 },
    .{ 0, 40, 240 },
    .{ 0, 49, 1 },
    .{ 0, 65, 0 },
    .{ 0, 81, 31 },
    .{ 0, 97, 0 },
    .{ 0, 113, 0 },
    .{ 0, 129, 15 },
    .{ 0, 53, 1 },
    .{ 0, 69, 0 },
    .{ 0, 85, 31 },
    .{ 0, 101, 0 },
    .{ 0, 117, 0 },
    .{ 0, 133, 15 },
    .{ 0, 57, 1 },
    .{ 0, 73, 0 },
    .{ 0, 89, 31 },
    .{ 0, 105, 0 },
    .{ 0, 121, 0 },
    .{ 0, 137, 15 },
    .{ 0, 61, 1 },
    .{ 0, 77, 0 },
    .{ 0, 93, 31 },
    .{ 0, 109, 0 },
    .{ 0, 125, 0 },
    .{ 0, 141, 15 },
    .{ 0, 177, 7 },
    .{ 0, 165, 34 },
    .{ 0, 161, 105 },
    .{ 0, 40, 241 },
    .{ 0, 50, 1 },
    .{ 0, 66, 0 },
    .{ 0, 82, 31 },
    .{ 0, 98, 0 },
    .{ 0, 114, 0 },
    .{ 0, 130, 15 },
    .{ 0, 54, 1 },
    .{ 0, 70, 0 },
    .{ 0, 86, 31 },
    .{ 0, 102, 0 },
    .{ 0, 118, 0 },
    .{ 0, 134, 15 },
    .{ 0, 58, 1 },
    .{ 0, 74, 0 },
    .{ 0, 90, 31 },
    .{ 0, 106, 0 },
    .{ 0, 122, 0 },
    .{ 0, 138, 15 },
    .{ 0, 62, 1 },
    .{ 0, 78, 0 },
    .{ 0, 94, 31 },
    .{ 0, 110, 0 },
    .{ 0, 126, 0 },
    .{ 0, 142, 15 },
    .{ 0, 178, 7 },
    .{ 0, 166, 34 },
    .{ 0, 162, 105 },
    .{ 0, 40, 242 },
    .{ 0, 0, 80 },
    .{ 0, 1, 0 },
    .{ 0, 2, 100 },
    .{ 0, 3, 0 },
    .{ 0, 4, 120 },
    .{ 0, 5, 0 },
    .{ 0, 6, 13 },
    .{ 0, 7, 0 },
    .{ 0, 8, 16 },
    .{ 0, 9, 16 },
    .{ 0, 10, 16 },
    .{ 0, 11, 120 },
    .{ 0, 12, 0 },
    .{ 0, 13, 10 },
    .{ 0, 36, 255 },
    .{ 0, 37, 3 },
    .{ 0, 38, 255 },
    .{ 0, 39, 15 },
    .{ 65080, 160, 97 },
    .{ 65080, 6, 2 },
    .{ 130160, 160, 98 },
    .{ 130160, 6, 3 },
    .{ 195240, 160, 99 },
    .{ 195240, 6, 4 },
    .{ 260320, 160, 100 },
    .{ 260320, 6, 5 },
    .{ 325400, 160, 101 },
    .{ 325400, 6, 6 },
    .{ 390480, 160, 102 },
    .{ 390480, 6, 7 },
    .{ 455560, 160, 103 },
    .{ 455560, 6, 8 },
    .{ 520640, 160, 104 },
    .{ 520640, 6, 9 },
    .{ 585720, 160, 105 },
    .{ 585720, 6, 10 },
    .{ 650800, 160, 106 },
    .{ 650800, 6, 11 },
    .{ 715880, 160, 107 },
    .{ 715880, 6, 12 },
    .{ 780960, 160, 108 },
    .{ 780960, 6, 13 },
    .{ 846040, 160, 109 },
    .{ 846040, 6, 14 },
    .{ 911120, 160, 110 },
    .{ 911120, 6, 15 },
    .{ 976200, 160, 111 },
    .{ 976200, 6, 16 },
    .{ 1041280, 160, 112 },
    .{ 1041280, 6, 17 },
    .{ 1106360, 160, 113 },
    .{ 1106360, 6, 18 },
    .{ 1171440, 160, 114 },
    .{ 1171440, 6, 19 },
    .{ 1236520, 160, 115 },
    .{ 1236520, 6, 20 },
    .{ 1301600, 160, 116 },
    .{ 1301600, 6, 21 },
    .{ 1366680, 160, 117 },
    .{ 1366680, 6, 22 },
    .{ 1431760, 160, 118 },
    .{ 1431760, 6, 23 },
    .{ 1496840, 160, 119 },
    .{ 1496840, 6, 24 },
    .{ 1561920, 160, 120 },
    .{ 1561920, 6, 25 },
    .{ 1627000, 160, 121 },
    .{ 1627000, 6, 26 },
    .{ 1692080, 160, 122 },
    .{ 1692080, 6, 27 },
    .{ 1757160, 160, 123 },
    .{ 1757160, 6, 28 },
    .{ 1822240, 160, 124 },
    .{ 1822240, 6, 29 },
    .{ 1887320, 160, 125 },
    .{ 1887320, 6, 30 },
    .{ 1952400, 160, 126 },
    .{ 1952400, 6, 31 },
    .{ 2017480, 160, 127 },
    .{ 2017480, 6, 1 },
    .{ 2082560, 160, 96 },
    .{ 2082560, 6, 2 },
    .{ 2147640, 160, 97 },
    .{ 2147640, 6, 3 },
    .{ 2212720, 160, 98 },
    .{ 2212720, 6, 4 },
    .{ 2277800, 160, 99 },
    .{ 2277800, 6, 5 },
    .{ 2342880, 160, 100 },
    .{ 2342880, 6, 6 },
    .{ 2407960, 160, 101 },
    .{ 2407960, 6, 7 },
    .{ 2473040, 160, 102 },
    .{ 2473040, 6, 8 },
    .{ 2538120, 160, 103 },
    .{ 2538120, 6, 9 },
    .{ 2603200, 160, 104 },
    .{ 2603200, 6, 10 },
    .{ 2668280, 160, 105 },
    .{ 2668280, 6, 11 },
    .{ 2733360, 160, 106 },
    .{ 2733360, 6, 12 },
    .{ 2798440, 160, 107 },
    .{ 2798440, 6, 13 },
    .{ 2863520, 160, 108 },
    .{ 2863520, 6, 14 },
    .{ 2928600, 160, 109 },
    .{ 2928600, 6, 15 },
    .{ 2993680, 160, 110 },
    .{ 2993680, 6, 16 },
    .{ 3058760, 160, 111 },
    .{ 3058760, 6, 17 },
    .{ 3123840, 160, 112 },
    .{ 3123840, 6, 18 },
    .{ 3188920, 160, 113 },
    .{ 3188920, 6, 19 },
    .{ 3254000, 160, 114 },
    .{ 3254000, 6, 20 },
    .{ 3319080, 160, 115 },
    .{ 3319080, 6, 21 },
    .{ 3384160, 160, 116 },
    .{ 3384160, 6, 22 },
    .{ 3449240, 160, 117 },
    .{ 3449240, 6, 23 },
    .{ 3514320, 160, 118 },
    .{ 3514320, 6, 24 },
    .{ 3579400, 160, 119 },
    .{ 3579400, 6, 25 },
    .{ 3644480, 160, 120 },
    .{ 3644480, 6, 26 },
    .{ 3709560, 160, 121 },
    .{ 3709560, 6, 27 },
    .{ 3774640, 160, 122 },
    .{ 3774640, 6, 28 },
    .{ 3839720, 160, 123 },
    .{ 3839720, 6, 29 },
    .{ 3904800, 160, 124 },
    .{ 3904800, 6, 30 },
    .{ 3969880, 160, 125 },
    .{ 3969880, 6, 31 },
    .{ 4034960, 160, 126 },
    .{ 4034960, 6, 1 },
    .{ 4100040, 160, 127 },
    .{ 4100040, 6, 2 },
    .{ 4165120, 160, 96 },
    .{ 4165120, 6, 3 },
    .{ 4230200, 160, 97 },
    .{ 4230200, 6, 4 },
    .{ 4295280, 160, 98 },
    .{ 4295280, 6, 5 },
    .{ 4360360, 160, 99 },
    .{ 4360360, 6, 6 },
    .{ 4425440, 160, 100 },
    .{ 4425440, 6, 7 },
    .{ 4490520, 160, 101 },
    .{ 4490520, 6, 8 },
    .{ 4555600, 160, 102 },
    .{ 4555600, 6, 9 },
    .{ 4620680, 160, 103 },
    .{ 4620680, 6, 10 },
    .{ 4685760, 160, 104 },
    .{ 4685760, 6, 11 },
    .{ 4750840, 160, 105 },
    .{ 4750840, 6, 12 },
    .{ 4815920, 160, 106 },
    .{ 4815920, 6, 13 },
    .{ 4881000, 160, 107 },
    .{ 4881000, 6, 14 },
    .{ 4946080, 160, 108 },
    .{ 4946080, 6, 15 },
    .{ 5011160, 160, 109 },
    .{ 5011160, 6, 16 },
    .{ 5076240, 160, 110 },
    .{ 5076240, 6, 17 },
    .{ 5141320, 160, 111 },
    .{ 5141320, 6, 18 },
    .{ 5206400, 160, 112 },
    .{ 5206400, 6, 19 },
    .{ 5271480, 160, 113 },
    .{ 5271480, 6, 20 },
    .{ 5336560, 160, 114 },
    .{ 5336560, 6, 21 },
    .{ 5401640, 160, 115 },
    .{ 5401640, 6, 22 },
    .{ 5466720, 160, 116 },
    .{ 5466720, 6, 23 },
    .{ 5531800, 160, 117 },
    .{ 5531800, 6, 24 },
    .{ 5596880, 160, 118 },
    .{ 5596880, 6, 25 },
    .{ 5661960, 160, 119 },
    .{ 5661960, 6, 26 },
    .{ 5727040, 160, 120 },
    .{ 5727040, 6, 27 },
    .{ 5792120, 160, 121 },
    .{ 5792120, 6, 28 },
    .{ 5857200, 160, 122 },
    .{ 5857200, 6, 29 },
    .{ 5922280, 160, 123 },
    .{ 5922280, 6, 30 },
    .{ 5987360, 160, 124 },
    .{ 5987360, 6, 31 },
    .{ 6052440, 160, 125 },
    .{ 6052440, 6, 1 },
    .{ 6117520, 160, 126 },
    .{ 6117520, 6, 2 },
    .{ 6182600, 160, 127 },
    .{ 6182600, 6, 3 },
    .{ 6247680, 160, 96 },
    .{ 6247680, 6, 4 },
    .{ 6312760, 160, 97 },
    .{ 6312760, 6, 5 },
    .{ 6377840, 160, 98 },
    .{ 6377840, 6, 6 },
    .{ 6442920, 160, 99 },
    .{ 6442920, 6, 7 },
    .{ 6508000, 160, 100 },
    .{ 6508000, 6, 8 },
    .{ 6573080, 160, 101 },
    .{ 6573080, 6, 9 },
    .{ 6638160, 160, 102 },
    .{ 6638160, 6, 10 },
    .{ 6703240, 160, 103 },
    .{ 6703240, 6, 11 },
    .{ 6768320, 160, 104 },
    .{ 6768320, 6, 12 },
    .{ 6833400, 160, 105 },
    .{ 6833400, 6, 13 },
    .{ 6898480, 160, 106 },
    .{ 6898480, 6, 14 },
    .{ 6963560, 160, 107 },
    .{ 6963560, 6, 15 },
    .{ 7028640, 160, 108 },
    .{ 7028640, 6, 16 },
    .{ 7093720, 160, 109 },
    .{ 7093720, 6, 17 },
    .{ 7158800, 160, 110 },
    .{ 7158800, 6, 18 },
    .{ 7223880, 160, 111 },
    .{ 7223880, 6, 19 },
    .{ 7288960, 160, 112 },
    .{ 7288960, 6, 20 },
    .{ 7354040, 160, 113 },
    .{ 7354040, 6, 21 },
    .{ 7419120, 160, 114 },
    .{ 7419120, 6, 22 },
    .{ 7484200, 160, 115 },
    .{ 7484200, 6, 23 },
    .{ 7549280, 160, 116 },
    .{ 7549280, 6, 24 },
    .{ 7614360, 160, 117 },
    .{ 7614360, 6, 25 },
    .{ 7679440, 160, 118 },
    .{ 7679440, 6, 26 },
    .{ 7744520, 160, 119 },
    .{ 7744520, 6, 27 },
    .{ 7809600, 160, 120 },
    .{ 7809600, 6, 28 },
    .{ 7874680, 160, 121 },
    .{ 7874680, 6, 29 },
    .{ 7939760, 160, 122 },
    .{ 7939760, 6, 30 },
    .{ 8004840, 160, 123 },
    .{ 8004840, 6, 31 },
    .{ 8069920, 160, 124 },
    .{ 8069920, 6, 1 },
    .{ 8135000, 160, 125 },
    .{ 8135000, 6, 2 },
    .{ 8200080, 160, 126 },
    .{ 8200080, 6, 3 },
    .{ 8265160, 160, 127 },
    .{ 8265160, 6, 4 },
    .{ 8330240, 160, 96 },
    .{ 8330240, 6, 5 },
    .{ 8395320, 160, 97 },
    .{ 8395320, 6, 6 },
    .{ 8460400, 160, 98 },
    .{ 8460400, 6, 7 },
    .{ 8525480, 160, 99 },
    .{ 8525480, 6, 8 },
    .{ 8590560, 160, 100 },
    .{ 8590560, 6, 9 },
    .{ 8655640, 160, 101 },
    .{ 8655640, 6, 10 },
    .{ 8720720, 160, 102 },
    .{ 8720720, 6, 11 },
    .{ 8785800, 160, 103 },
    .{ 8785800, 6, 12 },
    .{ 8850880, 160, 104 },
    .{ 8850880, 6, 13 },
    .{ 8915960, 160, 105 },
    .{ 8915960, 6, 14 },
    .{ 8981040, 160, 106 },
    .{ 8981040, 6, 15 },
    .{ 9046120, 160, 107 },
    .{ 9046120, 6, 16 },
    .{ 9111200, 160, 108 },
    .{ 9111200, 6, 17 },
    .{ 9176280, 160, 109 },
    .{ 9176280, 6, 18 },
    .{ 9241360, 160, 110 },
    .{ 9241360, 6, 19 },
    .{ 9306440, 160, 111 },
    .{ 9306440, 6, 20 },
    .{ 9371520, 160, 112 },
    .{ 9371520, 6, 21 },
    .{ 9436600, 160, 113 },
    .{ 9436600, 6, 22 },
    .{ 9501680, 160, 114 },
    .{ 9501680, 6, 23 },
    .{ 9566760, 160, 115 },
    .{ 9566760, 6, 24 },
    .{ 9631840, 160, 116 },
    .{ 9631840, 6, 25 },
    .{ 9696920, 160, 117 },
    .{ 9696920, 6, 26 },
    .{ 9762000, 160, 118 },
    .{ 9762000, 6, 27 },
    .{ 9827080, 160, 119 },
    .{ 9827080, 6, 28 },
    .{ 9892160, 160, 120 },
    .{ 9892160, 6, 29 },
    .{ 9957240, 160, 121 },
    .{ 9957240, 6, 30 },
    .{ 10022320, 160, 122 },
    .{ 10022320, 6, 31 },
    .{ 10087400, 160, 123 },
    .{ 10087400, 6, 1 },
    .{ 10152480, 160, 124 },
    .{ 10152480, 6, 2 },
    .{ 10217560, 160, 125 },
    .{ 10217560, 6, 3 },
    .{ 10282640, 160, 126 },
    .{ 10282640, 6, 4 },
    .{ 10347720, 160, 127 },
    .{ 10347720, 6, 5 },
    .{ 10412800, 160, 96 },
    .{ 10412800, 6, 6 },
    .{ 10477880, 160, 97 },
    .{ 10477880, 6, 7 },
    .{ 10542960, 160, 98 },
    .{ 10542960, 6, 8 },
    .{ 10608040, 160, 99 },
    .{ 10608040, 6, 9 },
    .{ 10673120, 160, 100 },
    .{ 10673120, 6, 10 },
    .{ 10738200, 160, 101 },
    .{ 10738200, 6, 11 },
    .{ 10803280, 160, 102 },
    .{ 10803280, 6, 12 },
    .{ 10868360, 160, 103 },
    .{ 10868360, 6, 13 },
    .{ 10933440, 160, 104 },
    .{ 10933440, 6, 14 },
    .{ 10998520, 160, 105 },
    .{ 10998520, 6, 15 },
    .{ 11063600, 160, 106 },
    .{ 11063600, 6, 16 },
    .{ 11128680, 160, 107 },
    .{ 11128680, 6, 17 },
    .{ 11193760, 160, 108 },
    .{ 11193760, 6, 18 },
    .{ 11258840, 160, 109 },
    .{ 11258840, 6, 19 },
    .{ 11323920, 160, 110 },
    .{ 11323920, 6, 20 },
    .{ 11389000, 160, 111 },
    .{ 11389000, 6, 21 },
    .{ 11454080, 160, 112 },
    .{ 11454080, 6, 22 },
    .{ 11519160, 160, 113 },
    .{ 11519160, 6, 23 },
    .{ 11584240, 160, 114 },
    .{ 11584240, 6, 24 },
    .{ 11649320, 160, 115 },
    .{ 11649320, 6, 25 },
    .{ 11714400, 160, 116 },
    .{ 11714400, 6, 26 },
    .{ 11779480, 160, 117 },
    .{ 11779480, 6, 27 },
    .{ 11844560, 160, 118 },
    .{ 11844560, 6, 28 },
    .{ 11909640, 160, 119 },
    .{ 11909640, 6, 29 },
    .{ 11974720, 160, 120 },
    .{ 11974720, 6, 30 },
    .{ 12039800, 160, 121 },
    .{ 12039800, 6, 31 },
    .{ 12104880, 160, 122 },
    .{ 12104880, 6, 1 },
    .{ 12169960, 160, 123 },
    .{ 12169960, 6, 2 },
    .{ 12235040, 160, 124 },
    .{ 12235040, 6, 3 },
    .{ 12300120, 160, 125 },
    .{ 12300120, 6, 4 },
    .{ 12365200, 160, 126 },
    .{ 12365200, 6, 5 },
    .{ 12430280, 160, 127 },
    .{ 12430280, 6, 6 },
    .{ 12495360, 160, 96 },
    .{ 12495360, 6, 7 },
    .{ 12560440, 160, 97 },
    .{ 12560440, 6, 8 },
    .{ 12625520, 160, 98 },
    .{ 12625520, 6, 9 },
    .{ 12690600, 160, 99 },
    .{ 12690600, 6, 10 },
    .{ 12755680, 160, 100 },
    .{ 12755680, 6, 11 },
    .{ 12820760, 160, 101 },
    .{ 12820760, 6, 12 },
    .{ 12885840, 160, 102 },
    .{ 12885840, 6, 13 },
    .{ 12950920, 160, 103 },
    .{ 12950920, 6, 14 },
    .{ 13016000, 160, 104 },
    .{ 13016000, 6, 15 },
    .{ 13081080, 160, 105 },
    .{ 13081080, 6, 16 },
    .{ 13146160, 160, 106 },
    .{ 13146160, 6, 17 },
    .{ 13211240, 160, 107 },
    .{ 13211240, 6, 18 },
    .{ 13276320, 160, 108 },
    .{ 13276320, 6, 19 },
    .{ 13341400, 160, 109 },
    .{ 13341400, 6, 20 },
    .{ 13406480, 160, 110 },
    .{ 13406480, 6, 21 },
    .{ 13471560, 160, 111 },
    .{ 13471560, 6, 22 },
    .{ 13536640, 160, 112 },
    .{ 13536640, 6, 23 },
    .{ 13601720, 160, 113 },
    .{ 13601720, 6, 24 },
    .{ 13666800, 160, 114 },
    .{ 13666800, 6, 25 },
    .{ 13731880, 160, 115 },
    .{ 13731880, 6, 26 },
    .{ 13796960, 160, 116 },
    .{ 13796960, 6, 27 },
    .{ 13862040, 160, 117 },
    .{ 13862040, 6, 28 },
    .{ 13927120, 160, 118 },
    .{ 13927120, 6, 29 },
    .{ 13992200, 160, 119 },
    .{ 13992200, 6, 30 },
    .{ 14057280, 160, 120 },
    .{ 14057280, 6, 31 },
    .{ 14122360, 160, 121 },
    .{ 14122360, 6, 1 },
    .{ 14187440, 160, 122 },
    .{ 14187440, 6, 2 },
    .{ 14252520, 160, 123 },
    .{ 14252520, 6, 3 },
    .{ 14317600, 160, 124 },
    .{ 14317600, 6, 4 },
    .{ 14382680, 160, 125 },
    .{ 14382680, 6, 5 },
    .{ 14447760, 160, 126 },
    .{ 14447760, 6, 6 },
    .{ 14512840, 160, 127 },
    .{ 14512840, 6, 7 },
    .{ 14577920, 160, 96 },
    .{ 14577920, 6, 8 },
    .{ 14643000, 160, 97 },
    .{ 14643000, 6, 9 },
    .{ 14708080, 160, 98 },
    .{ 14708080, 6, 10 },
    .{ 14773160, 160, 99 },
    .{ 14773160, 6, 11 },
    .{ 14838240, 160, 100 },
    .{ 14838240, 6, 12 },
    .{ 14903320, 160, 101 },
    .{ 14903320, 6, 13 },
    .{ 14968400, 160, 102 },
    .{ 14968400, 6, 14 },
    .{ 15033480, 160, 103 },
    .{ 15033480, 6, 15 },
    .{ 15098560, 160, 104 },
    .{ 15098560, 6, 16 },
    .{ 15163640, 160, 105 },
    .{ 15163640, 6, 17 },
    .{ 15228720, 160, 106 },
    .{ 15228720, 6, 18 },
    .{ 15293800, 160, 107 },
    .{ 15293800, 6, 19 },
    .{ 15358880, 160, 108 },
    .{ 15358880, 6, 20 },
    .{ 15423960, 160, 109 },
    .{ 15423960, 6, 21 },
    .{ 15489040, 160, 110 },
    .{ 15489040, 6, 22 },
    .{ 15554120, 160, 111 },
    .{ 15554120, 6, 23 },
    .{ 15619200, 160, 112 },
    .{ 15619200, 6, 24 },
    .{ 15684280, 160, 113 },
    .{ 15684280, 6, 25 },
    .{ 15749360, 160, 114 },
    .{ 15749360, 6, 26 },
    .{ 15814440, 160, 115 },
    .{ 15814440, 6, 27 },
    .{ 15879520, 160, 116 },
    .{ 15879520, 6, 28 },
    .{ 15944600, 160, 117 },
    .{ 15944600, 6, 29 },
    .{ 16009680, 160, 118 },
    .{ 16009680, 6, 30 },
    .{ 16074760, 160, 119 },
    .{ 16074760, 6, 31 },
    .{ 16139840, 160, 120 },
    .{ 16139840, 6, 1 },
    .{ 16204920, 160, 121 },
    .{ 16204920, 6, 2 },
    .{ 16270000, 160, 122 },
    .{ 16270000, 6, 3 },
    .{ 16335080, 160, 123 },
    .{ 16335080, 6, 4 },
    .{ 16400160, 160, 124 },
    .{ 16400160, 6, 5 },
    .{ 16465240, 160, 125 },
    .{ 16465240, 6, 6 },
    .{ 16530320, 160, 126 },
    .{ 16530320, 6, 7 },
    .{ 16595400, 160, 127 },
    .{ 16595400, 6, 8 },
    .{ 16660480, 160, 96 },
    .{ 16660480, 6, 9 },
    .{ 16725560, 160, 97 },
    .{ 16725560, 6, 10 },
    .{ 16790640, 160, 98 },
    .{ 16790640, 6, 11 },
    .{ 16855720, 160, 99 },
    .{ 16855720, 6, 12 },
    .{ 16920800, 160, 100 },
    .{ 16920800, 6, 13 },
    .{ 16985880, 160, 101 },
    .{ 16985880, 6, 14 },
    .{ 17050960, 160, 102 },
    .{ 17050960, 6, 15 },
    .{ 17116040, 160, 103 },
    .{ 17116040, 6, 16 },
    .{ 17181120, 160, 104 },
    .{ 17181120, 6, 17 },
    .{ 17246200, 160, 105 },
    .{ 17246200, 6, 18 },
    .{ 17311280, 160, 106 },
    .{ 17311280, 6, 19 },
    .{ 17376360, 160, 107 },
    .{ 17376360, 6, 20 },
    .{ 17441440, 160, 108 },
    .{ 17441440, 6, 21 },
    .{ 17506520, 160, 109 },
    .{ 17506520, 6, 22 },
    .{ 17571600, 160, 110 },
    .{ 17571600, 6, 23 },
    .{ 17636680, 160, 111 },
    .{ 17636680, 6, 24 },
    .{ 17701760, 160, 112 },
    .{ 17701760, 6, 25 },
    .{ 17766840, 160, 113 },
    .{ 17766840, 6, 26 },
    .{ 17831920, 160, 114 },
    .{ 17831920, 6, 27 },
    .{ 17897000, 160, 115 },
    .{ 17897000, 6, 28 },
    .{ 17962080, 160, 116 },
    .{ 17962080, 6, 29 },
    .{ 18027160, 160, 117 },
    .{ 18027160, 6, 30 },
    .{ 18092240, 160, 118 },
    .{ 18092240, 6, 31 },
    .{ 18157320, 160, 119 },
    .{ 18157320, 6, 1 },
    .{ 18222400, 160, 120 },
    .{ 18222400, 6, 2 },
    .{ 18287480, 160, 121 },
    .{ 18287480, 6, 3 },
    .{ 18352560, 160, 122 },
    .{ 18352560, 6, 4 },
    .{ 18417640, 160, 123 },
    .{ 18417640, 6, 5 },
    .{ 18482720, 160, 124 },
    .{ 18482720, 6, 6 },
    .{ 18547800, 160, 125 },
    .{ 18547800, 6, 7 },
    .{ 18612880, 160, 126 },
    .{ 18612880, 6, 8 },
    .{ 18677960, 160, 127 },
    .{ 18677960, 6, 9 },
    .{ 18743040, 160, 96 },
    .{ 18743040, 6, 10 },
    .{ 18808120, 160, 97 },
    .{ 18808120, 6, 11 },
    .{ 18873200, 160, 98 },
    .{ 18873200, 6, 12 },
    .{ 18938280, 160, 99 },
    .{ 18938280, 6, 13 },
    .{ 19003360, 160, 100 },
    .{ 19003360, 6, 14 },
    .{ 19068440, 160, 101 },
    .{ 19068440, 6, 15 },
    .{ 19133520, 160, 102 },
    .{ 19133520, 6, 16 },
    .{ 19198600, 160, 103 },
    .{ 19198600, 6, 17 },
    .{ 19263680, 160, 104 },
    .{ 19263680, 6, 18 },
    .{ 19328760, 160, 105 },
    .{ 19328760, 6, 19 },
    .{ 19393840, 160, 106 },
    .{ 19393840, 6, 20 },
    .{ 19458920, 160, 107 },
    .{ 19458920, 6, 21 },
};

fn wireEvents() [writes.len * 64]u8 {
    var wire: [writes.len * 64]u8 = undefined;
    for (writes, 0..) |v, i| {
        for (0..2) |port| {
            const e = wire[i * 64 + port * 32 ..][0..32];
            std.mem.writeInt(u64, e[0..8], v[0], .little);
            std.mem.writeInt(u64, e[8..16], 0, .little);
            std.mem.writeInt(u64, e[16..24], port, .little);
            std.mem.writeInt(u64, e[24..32], v[port + 1], .little);
        }
    }
    return wire;
}
fn sameState(a: *anyopaque, b: *anyopaque) !void {
    try t.expectEqual(k.sigma_ymfm_time(a), k.sigma_ymfm_time(b));
    try t.expectEqual(k.sigma_ymfm_deadline(a), k.sigma_ymfm_deadline(b));
    var sa: u8 = 0;
    var ia: u8 = 0;
    var sb: u8 = 0;
    var ib: u8 = 0;
    k.sigma_ymfm_state(a, &sa, &ia);
    k.sigma_ymfm_state(b, &sb, &ib);
    try t.expectEqual(sa, sb);
    try t.expectEqual(ia, ib);
}
test "YM2203 Timer B first expiry follows the FM clock that starts at tick 0" {
    // Issue #12: the FM engine is clocked at tick 0 and then each 72 ticks (prescaler 6),
    // and Timer B's first period is shortened by the low four bits of that count.
    const p = sigma_ymfm_create(2203, 4000000, 48000, 2).?;
    defer sigma_ymfm_destroy(p);
    const cases = [_][2]u64{ .{ 0, 293688 }, .{ 24, 293712 }, .{ 72, 293688 }, .{ 1080, 294840 }, .{ 1152, 294840 } };
    for (cases) |case| {
        sigma_ymfm_reset(p);
        var v: u8 = 0;
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, case[0], 0, 0x26, 0, &v));
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, case[0], 1, 1, 0, &v));
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, case[0], 0, 0x27, 0, &v));
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, case[0], 1, 0x0a, 0, &v));
        try t.expectEqual(case[1], k.sigma_ymfm_deadline(p));
    }
}
test "YM2203 Timer B first expiry is exact with prescaler 3" {
    // Issue #12: with prescaler 3 the FM engine is clocked each 36 ticks, evenly, so the
    // timer set at tick 532 after 15 FM steps expires at 532 + (16 * 255 - 15) * 36.
    const p = sigma_ymfm_create(2203, 4000000, 48000, 2).?;
    defer sigma_ymfm_destroy(p);
    var v: u8 = 0;
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, 14, 0, 0x2e, 0, &v));
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, 496, 0, 0x26, 0, &v));
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, 496, 1, 1, 0, &v));
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, 532, 0, 0x27, 0, &v));
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, 532, 1, 0x0a, 0, &v));
    try t.expectEqual(@as(u64, 146872), k.sigma_ymfm_deadline(p));
}
test "YM2203 ROM-free FM SSG noise envelope timers IRQ BUSY and exact resumptions" {
    const a = sigma_ymfm_create(2203, 4000000, 48000, 1).?;
    defer sigma_ymfm_destroy(a);
    const b = sigma_ymfm_create(2203, 4000000, 48000, 1).?;
    defer sigma_ymfm_destroy(b);
    const wire = wireEvents();
    const out = try t.allocator.alloc(u8, 234288 * 2);
    defer t.allocator.free(out);
    const split = try t.allocator.alloc(u8, out.len);
    defer t.allocator.free(split);
    var ne: usize = 0;
    var nf: usize = 0;
    var reached: u64 = 0;
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(a, &wire, writes.len * 2, 19524000, out.ptr, 234288, &ne, &nf, &reached));
    try t.expectEqual(@as(usize, 234288), nf);
    var sum: u64 = 0;
    for (out) |v| sum += v;
    try t.expectEqual(@as(u64, 58997036), sum);
    // Small inclusive RUNs, with identical events and phases.
    var ei: usize = 0;
    var offset: usize = 0;
    for (0..300) |frame| {
        const end = (frame + 1) * 65080;
        var last = ei;
        while (last < writes.len * 2 and writes[last / 2][0] <= end) : (last += 1) {}
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, wire[ei * 32 ..].ptr, last - ei, end, split[offset * 2 ..].ptr, 234288 - offset, &ne, &nf, &reached));
        ei += ne;
        offset += nf;
    }
    try t.expectEqualSlices(u8, out, split);
    try sameState(a, b);
    // Tiny output capacities include a zero-capacity call. Drain even after target.
    sigma_ymfm_reset(b);
    ei = 0;
    offset = 0;
    var iteration: usize = 0;
    while (offset < 234288 or ei < writes.len * 2 or reached != 19524000) : (iteration += 1) {
        const cap: usize = switch (iteration % 3) {
            0 => 0,
            1 => 1,
            else => 3,
        };
        var buf: [6]u8 = undefined;
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, wire[ei * 32 ..].ptr, writes.len * 2 - ei, 19524000, &buf, cap, &ne, &nf, &reached));
        @memcpy(split[offset * 2 ..][0 .. nf * 2], buf[0 .. nf * 2]);
        ei += ne;
        offset += nf;
        try t.expect(iteration < 1000000);
    }
    try t.expectEqualSlices(u8, out, split);
    try sameState(a, b);
    // Mixed bus operations and RUN; READ at the same tick does not discard samples.
    sigma_ymfm_reset(b);
    offset = 0;
    var v: u8 = 0;
    for (writes) |w| {
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(b, w[0], 0, @intCast(w[1]), 0, &v));
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(b, w[0], 1, @intCast(w[2]), 0, &v));
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(b, w[0], 0, 0, 1, &v));
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, &wire, 0, w[0], split[offset * 2 ..].ptr, 234288 - offset, &ne, &nf, &reached));
        offset += nf;
    }
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, &wire, 0, 19524000, split[offset * 2 ..].ptr, 234288 - offset, &ne, &nf, &reached));
    offset += nf;
    try t.expectEqual(@as(usize, 234288), offset);
    try t.expectEqualSlices(u8, out, split);
    try sameState(a, b);
    sigma_ymfm_reset(b);
    var initial: usize = 0;
    while (writes[initial][0] == 0) : (initial += 1) {}
    _ = k.sigma_ymfm_run(b, &wire, initial * 2, 0, split.ptr, 0, &ne, &nf, &reached);
    var status: u8 = 0;
    var irq: u8 = 0;
    k.sigma_ymfm_state(b, &status, &irq);
    try t.expect(status & 128 != 0);
    try t.expect(k.sigma_ymfm_deadline(b) != std.math.maxInt(u64));
    _ = k.sigma_ymfm_run(b, &wire, 0, 20000, split.ptr, 1000, &ne, &nf, &reached);
    k.sigma_ymfm_state(b, &status, &irq);
    try t.expectEqual(@as(u8, 3), status & 3);
    try t.expectEqual(@as(u8, 1), irq);
    try t.expect(status & 128 == 0);
}
test "FIFO full bus failure is atomic including timers and PCM" {
    const a = sigma_ymfm_create(2203, 4000000, 48000, 1).?;
    defer sigma_ymfm_destroy(a);
    const b = sigma_ymfm_create(2203, 4000000, 48000, 1).?;
    defer sigma_ymfm_destroy(b);
    var v: u8 = 0;
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(a, 341334, 0, 8, 0, &v));
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(b, 341334, 0, 8, 0, &v));
    try t.expectEqual(@as(c_int, 2), k.sigma_ymfm_bus(a, 341417, 1, 15, 0, &v));
    try sameState(a, b);
    try t.expectEqual(@as(c_int, 2), k.sigma_ymfm_bus(a, 341417, 0, 0, 1, &v));
    try t.expectEqual(@as(u8, 0), v);
    try sameState(a, b);
    var oa: [8192]u8 = undefined;
    var ob: [8192]u8 = undefined;
    var ne: usize = 0;
    var nf: usize = 0;
    var reached: u64 = 0;
    _ = k.sigma_ymfm_run(a, &.{}, 0, 341334, &oa, 4096, &ne, &nf, &reached);
    _ = k.sigma_ymfm_run(b, &.{}, 0, 341334, &ob, 4096, &ne, &nf, &reached);
    try t.expectEqualSlices(u8, &oa, &ob);
}
const support = @import("support.zig");
fn bus(p: *anyopaque, tick: u64, port: u32, value: u32, read: bool) !u8 {
    var v: u8 = 0;
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_bus(p, tick, port, value, @intFromBool(read), &v));
    return v;
}
fn reg(p: *anyopaque, tick: u64, address: u32, value: u32) !void {
    _ = try bus(p, tick, 0, address, false);
    _ = try bus(p, tick, 1, value, false);
}
fn pinRead(p: *anyopaque, tick: u64, line: u32) !u8 {
    _ = try bus(p, tick, 0, 14 + line, false);
    return bus(p, tick, 1, 0, true);
}
fn record(e: *[32]u8, tick: u64, opcode: u64, port: u64, value: u64) void {
    for ([_]u64{ tick, opcode, port, value }, 0..) |v, i|
        std.mem.writeInt(u64, e[i * 8 ..][0..8], v, .little);
}
test "SSG input directions order reset and RUN equivalence" {
    const a = sigma_ymfm_create(2203, 4000000, 48000, 1).?;
    defer sigma_ymfm_destroy(a);
    const b = sigma_ymfm_create(2203, 4000000, 48000, 1).?;
    defer sigma_ymfm_destroy(b);
    try reg(a, 0, 7, 0);
    try reg(b, 0, 7, 0);
    for (0..2) |line| try t.expectEqual(@as(u8, 255), try pinRead(a, 0, @intCast(line)));
    var wire: [32]u8 = undefined;
    var ne: usize = 0;
    var nf: usize = 0;
    var reached: u64 = 0;
    var oa: [120]u8 = undefined;
    var ob: [120]u8 = undefined;
    for (0..8) |i| {
        const tick: u64 = i * 500;
        const line: u32 = @intCast(i % 2);
        const value: u32 = @intCast(20 + i);
        const old: u8 = if (i < 2) 255 else @intCast(18 + i);
        try t.expectEqual(old, try pinRead(a, tick, line));
        try t.expectEqual(try pinRead(a, tick, line), try pinRead(b, tick, line));
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_input(a, tick, line, value));
        record(&wire, tick, 1, line, value);
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, &wire, 1, tick, &ob, 0, &ne, &nf, &reached));
        try t.expectEqual(@as(usize, 1), ne);
        try t.expectEqual(@as(u8, @intCast(value)), try pinRead(a, tick, line));
        try t.expectEqual(try pinRead(a, tick, line), try pinRead(b, tick, line));
        try sameState(a, b);
    }
    _ = k.sigma_ymfm_run(a, &wire, 0, 5000, &oa, 60, &ne, &nf, &reached);
    _ = k.sigma_ymfm_run(b, &wire, 0, 5000, &ob, 60, &ne, &nf, &reached);
    try t.expectEqualSlices(u8, &oa, &ob);
    try sameState(a, b);
    try reg(a, 5000, 7, 64);
    try reg(a, 5000, 14, 123);
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_input(a, 5000, 0, 42));
    try t.expectEqual(@as(u8, 123), try pinRead(a, 5000, 0));
    try t.expectEqual(@as(u8, 27), try pinRead(a, 5000, 1));
    try reg(a, 5000, 7, 0);
    try t.expectEqual(@as(u8, 42), try pinRead(a, 5000, 0));
    sigma_ymfm_reset(a);
    for (0..2) |line| try t.expectEqual(@as(u8, 255), try pinRead(a, 0, @intCast(line)));
}

test "PARTS32 full load mixing invariant and exact tiny and irregular resumptions" {
    // The same 300-frame workload as the existing S16LE regression.
    for (0..3) |mode| {
        const a = sigma_ymfm_create(2203, 4000000, 48000, 1).?;
        defer sigma_ymfm_destroy(a);
        const b = sigma_ymfm_create(2203, 4000000, 48000, 2).?;
        defer sigma_ymfm_destroy(b);
        var wire = wireEvents();
        // Suppress either FM key-ons or SSG amplitudes for isolated components.
        for (writes, 0..) |w, i| {
            if ((mode == 0 and w[1] >= 8 and w[1] <= 10) or (mode == 1 and w[1] == 40))
                std.mem.writeInt(u64, wire[i * 64 + 56 ..][0..8], 0, .little);
        }
        const count = 234288;
        const mono = try t.allocator.alloc(u8, count * 2);
        defer t.allocator.free(mono);
        const parts = try t.allocator.alloc(u8, count * 16);
        defer t.allocator.free(parts);
        const split = try t.allocator.alloc(u8, parts.len);
        defer t.allocator.free(split);
        var ne: usize = 0;
        var nf: usize = 0;
        var reached: u64 = 0;
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(a, &wire, writes.len * 2, 19524000, mono.ptr, count, &ne, &nf, &reached));
        try t.expectEqual(@as(usize, count), nf);
        try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, &wire, writes.len * 2, 19524000, parts.ptr, count, &ne, &nf, &reached));
        try t.expectEqual(@as(usize, count), nf);
        for (0..count) |i| {
            var sum: i64 = 0;
            for (0..4) |j| {
                const v = std.mem.readInt(i32, parts[i * 16 + j * 4 ..][0..4], .little);
                if ((mode == 0 and j != 0) or (mode == 1 and j == 0)) try t.expectEqual(@as(i32, 0), v);
                sum += v;
            }
            const mixed = @max(-32768, @min(32767, @divTrunc(sum, 4)));
            try t.expectEqual(mixed, @as(i64, std.mem.readInt(i16, mono[i * 2 ..][0..2], .little)));
        }
        for (0..2) |style| {
            sigma_ymfm_reset(b);
            var ei: usize = 0;
            var offset: usize = 0;
            var iteration: usize = 0;
            reached = 0;
            while (offset < count or ei < writes.len * 2 or reached != 19524000) : (iteration += 1) {
                const cap: usize = if (style == 0) ([_]usize{ 0, 1, 3 })[iteration % 3] else (iteration * 73 + 17) % 997;
                var buf: [996 * 16]u8 = undefined;
                try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, wire[ei * 32 ..].ptr, writes.len * 2 - ei, 19524000, &buf, cap, &ne, &nf, &reached));
                @memcpy(split[offset * 16 ..][0 .. nf * 16], buf[0 .. nf * 16]);
                ei += ne;
                offset += nf;
                try t.expect(iteration < 1000000);
            }
            try t.expectEqualSlices(u8, parts, split);
            try sameState(a, b);
        }
    }
}

test "FM7 exact one second frame count both formats irregular RUNs" {
    for ([_]u32{ 1, 2 }) |format| {
        const a = sigma_ymfm_create(2203, 1228800, 48000, format).?;
        defer sigma_ymfm_destroy(a);
        const size: usize = if (format == 2) 16 else 2;
        const out = try t.allocator.alloc(u8, 48000 * size);
        defer t.allocator.free(out);
        const split = try t.allocator.alloc(u8, out.len);
        defer t.allocator.free(split);
        var ne: usize = 0;
        var nf: usize = 0;
        var reached: u64 = 0;
        _ = k.sigma_ymfm_run(a, &.{}, 0, 1228800, out.ptr, 48000, &ne, &nf, &reached);
        try t.expectEqual(@as(usize, 48000), nf);
        try t.expectEqual(@as(u64, 1228800), reached);
        sigma_ymfm_reset(a);
        var total: usize = 0;
        var i: usize = 0;
        while (total < 48000 or reached != 1228800) : (i += 1) {
            const end = @min(@as(u64, 1228800), k.sigma_ymfm_time(a) + 31 + (i * 97) % 3001);
            const cap = @min(48000 - total, 1 + (i * 43) % 127);
            _ = k.sigma_ymfm_run(a, &.{}, 0, end, split[total * size ..].ptr, cap, &ne, &nf, &reached);
            total += nf;
            try t.expect(i < 100000);
        }
        try t.expectEqual(@as(usize, 48000), total);
        try t.expectEqualSlices(u8, out, split);
    }
}
fn call(m: *@import("../forth.zig").State, b: @import("../core/defs.zig").Builtin, args: []const @import("../forth.zig").Cell) !void {
    m.data_depth = 0;
    for (args) |v| try m.push(v);
    try k.execute(m, b);
}
fn create(m: *@import("../forth.zig").State) !void {
    try call(m, .snd_chip_create, &.{ 2203, 4000000, 48000, 1, 1 });
}
test "INPUT and PARTS32 FIFO failures preserve pins time state and PCM" {
    for ([_]u32{ 1, 2 }) |format| {
        const a = sigma_ymfm_create(2203, 4000000, 48000, format).?;
        defer sigma_ymfm_destroy(a);
        const b = sigma_ymfm_create(2203, 4000000, 48000, format).?;
        defer sigma_ymfm_destroy(b);
        for ([_]*anyopaque{ a, b }) |p| {
            try reg(p, 0, 7, 0);
            try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_input(p, 0, 0, 42));
            _ = try bus(p, 341334, 0, 14, false);
        }
        try t.expectEqual(@as(c_int, 2), k.sigma_ymfm_input(a, 341417, 0, 99));
        var v: u8 = 0;
        try t.expectEqual(@as(c_int, 2), k.sigma_ymfm_bus(a, 341417, 1, 77, 0, &v));
        try sameState(a, b);
        try t.expectEqual(@as(u8, 42), try pinRead(a, 341334, 0));
        _ = try pinRead(b, 341334, 0);
        for ([_][3]u64{ .{ 341334, 2, 0 }, .{ 341334, 0, 256 }, .{ 341333, 0, 0 } }) |args| {
            try t.expectEqual(@as(c_int, 1), k.sigma_ymfm_input(a, args[0], @intCast(args[1]), @intCast(args[2])));
            try sameState(a, b);
        }
        var oa: [4096 * 16]u8 = undefined;
        var ob: [4096 * 16]u8 = undefined;
        var ne: usize = 0;
        var nf: usize = 0;
        var reached: u64 = 0;
        _ = k.sigma_ymfm_run(a, &.{}, 0, 341334, &oa, 4096, &ne, &nf, &reached);
        try t.expectEqual(@as(usize, 4096), nf);
        _ = k.sigma_ymfm_run(b, &.{}, 0, 341334, &ob, 4096, &ne, &nf, &reached);
        const size: usize = if (format == 2) 16 else 2;
        try t.expectEqualSlices(u8, oa[0 .. 4096 * size], ob[0 .. 4096 * size]);
    }
}

test "VM INPUT errors and PARTS32 range validation handle precedence" {
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine("CREATE AREA 128 ALLOT AREA");
    const base = try m.pop();
    const address = try m.memoryAddress(base, 128);
    @memset(m.memory[address..][0..128], 0);
    try call(m, .snd_chip_create, &.{ 2203, 4000000, 48000, 1, 2 });
    try support.expectStack(m, &.{ 1, 0 });
    const chip = m.ymfm_handles[0].?;
    try call(m, .snd_chip_input, &.{ 12, 0, 10, 1 });
    try support.expectStack(m, &.{0});
    for ([_][4]i64{ .{ 1, 2, 10, 1 }, .{ 256, 0, 10, 1 }, .{ 1, 0, 9, 1 }, .{ 1, 0, -1, 1 } }) |args| {
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_input, &args));
        try t.expectEqual(@as(u64, 10), k.sigma_ymfm_time(chip));
    }
    try call(m, .snd_chip_input, &.{ 12, 0, 10, 17 });
    try support.expectStack(m, &.{-521});
    try call(m, .snd_chip_run, &.{ -1, 1, 10, -1, 1, 17 });
    try support.expectStack(m, &.{ 0, 0, 0, -521 });
    // PCM starts 8 bytes before the event: 2 bytes would fit, 16 overlap.
    record(m.memory[address + 32 ..][0..32], 10, 1, 0, 22);
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ base + 32, 1, 10, base + 24, 1, 1 }));
    // Last eight VM bytes cannot hold one PARTS32 frame.
    try t.expectError(error.InvalidAddress, call(m, .snd_chip_run, &.{ base, 0, 10, @intCast(m.memory.len - 8), 1, 1 }));
    try t.expectError(error.InvalidAddress, call(m, .snd_chip_run, &.{ base, 0, 10, -1, 1, 1 }));
    record(m.memory[address + 32 ..][0..32], 10, 2, 0, 22);
    const before = m.memory[address..][0..128].*;
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ base + 32, 1, 10, base + 64, 1, 1 }));
    try t.expectEqualSlices(u8, &before, m.memory[address..][0..128]);
    try t.expectEqual(@as(u64, 10), k.sigma_ymfm_time(chip));
    record(m.memory[address..][0..32], 10, 1, 0, 99);
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ base, 2, 10, base + 64, 1, 1 }));
    try t.expectEqual(@as(u8, 12), try pinRead(chip, 10, 0));
    try call(m, .snd_chip_input, &.{ 12, 0, 341334, 1 });
    try support.expectStack(m, &.{0});
    var status: u8 = 0;
    var irq: u8 = 0;
    k.sigma_ymfm_state(chip, &status, &irq);
    const deadline = k.sigma_ymfm_deadline(chip);
    try call(m, .snd_chip_input, &.{ 99, 0, 341417, 1 });
    try support.expectStack(m, &.{-528});
    try t.expectEqual(@as(u64, 341334), k.sigma_ymfm_time(chip));
    var after_status: u8 = 0;
    var after_irq: u8 = 0;
    k.sigma_ymfm_state(chip, &after_status, &after_irq);
    try t.expectEqual(status, after_status);
    try t.expectEqual(irq, after_irq);
    try t.expectEqual(deadline, k.sigma_ymfm_deadline(chip));
    try t.expectEqual(@as(u8, 12), try pinRead(chip, 341334, 0));
}

test "VM chip slots invalid handles lifetime and image restore" {
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    for (0..16) |i| {
        try create(m);
        try support.expectStack(m, &.{ @intCast(i + 1), 0 });
    }
    try create(m);
    try support.expectStack(m, &.{ 0, -528 });
    for ([_]i64{ 0, 17 }) |id| {
        try call(m, .snd_chip_time, &.{id});
        try support.expectStack(m, &.{ 0, -521 });
    }
    try call(m, .snd_chip_destroy, &.{1});
    try call(m, .snd_chip_time, &.{1});
    try support.expectStack(m, &.{ 0, -521 });
    k.deinit(m);
    try call(m, .snd_chip_state, &.{2});
    try support.expectStack(m, &.{ 0, 0, -521 });
    try create(m);
    m.data_depth = 0;
    try m.interpretLine(": CHIP-THROW -24 THROW ; ' CHIP-THROW CATCH DROP");
    try call(m, .snd_chip_time, &.{1});
    try support.expectStack(m, &.{ 0, 0 });
    m.data_depth = 0;
    try t.expectError(error.Aborted, m.interpretLine("ABORT"));
    try call(m, .snd_chip_time, &.{1});
    try support.expectStack(m, &.{ 0, 0 });
    m.data_depth = 0;
    if (@import("../core/defs.zig").image_enabled) {
        const image = try t.allocator.alloc(u8, try m.encodedSize());
        defer t.allocator.free(image);
        _ = try m.encodeImage(image);
        try m.restoreImage(image);
        try call(m, .snd_chip_time, &.{1});
        try support.expectStack(m, &.{ 0, -521 });
    }
}
test "VM rejected batches preserve output time and state" {
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine("CREATE EV 64 ALLOT CREATE PCM 64 ALLOT");
    try m.interpretLine("EV PCM");
    const pcm = try m.pop();
    const ev = try m.pop();
    try create(m);
    const h = m.ymfm_handles[0].?;
    const ea = try m.memoryAddress(ev, 64);
    const pa = try m.memoryAddress(pcm, 64);
    @memset(m.memory[pa..][0..64], 0x55);
    var before_status: u8 = 0;
    var before_irq: u8 = 0;
    k.sigma_ymfm_state(h, &before_status, &before_irq);
    const before_deadline = k.sigma_ymfm_deadline(h);
    const invalid = [_][4]u64{ .{ 0, 2, 0, 0 }, .{ 100, 0, 0, 0 }, .{ 0, 0, 2, 0 }, .{ 0, 0, 0, 256 } };
    for (invalid) |bad| {
        for (bad, 0..) |v, j| std.mem.writeInt(u64, m.memory[ea + j * 8 ..][0..8], v, .little);
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ ev, 1, 10, pcm, 32, 1 }));
        try t.expectEqual(@as(u64, 0), k.sigma_ymfm_time(h));
        var status: u8 = 0;
        var irq: u8 = 0;
        k.sigma_ymfm_state(h, &status, &irq);
        try t.expectEqual(before_status, status);
        try t.expectEqual(before_irq, irq);
        try t.expectEqual(before_deadline, k.sigma_ymfm_deadline(h));
        for (m.memory[pa..][0..64]) |v| try t.expectEqual(@as(u8, 0x55), v);
    }
    @memset(m.memory[ea..][0..64], 0);
    std.mem.writeInt(u64, m.memory[ea..][0..8], 5, .little);
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ ev, 2, 10, pcm, 1, 1 }));
    @memset(m.memory[ea..][0..64], 0);
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ ev, 1, 10, ev, 1, 1 }));
    try t.expectError(error.InvalidAddress, call(m, .snd_chip_run, &.{ -1, 1, 10, pcm, 1, 1 }));
    try t.expectError(error.InvalidAddress, call(m, .snd_chip_run, &.{ ev, 1, 10, -1, 1, 1 }));
    try call(m, .snd_chip_write, &.{ 0, 0, 10, 1 });
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ ev, 1, 10, pcm, 1, 1 }));
    try t.expectEqual(@as(u64, 10), k.sigma_ymfm_time(h));
}

test "worker policy refuses chip operations like PCM before dispatch" {
    const policy = @import("../core/task_policy.zig");
    const defs = @import("../core/defs.zig");
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    const operations = [_]defs.Builtin{ .snd_chip_create, .snd_chip_reset, .snd_chip_destroy, .snd_chip_write, .snd_chip_read, .snd_chip_run, .snd_chip_time, .snd_chip_state, .snd_chip_deadline, .snd_chip_input };
    for (operations) |b| try t.expectError(error.InvalidExecutionToken, policy.checkBuiltin(m, b));
    try policy.checkBuiltin(m, .snd_chip_ym2203);
    try policy.checkBuiltin(m, .snd_chip_s16le);
    try policy.checkBuiltin(m, .snd_chip_parts32);
}

// YM2608 fixtures are synthetic; no copyrighted rhythm ROM is required.
fn upper(p: *anyopaque, address: u32, value: u32) !void {
    _ = try bus(p, 0, 2, address, false);
    _ = try bus(p, 0, 3, value, false);
}
fn opnaLoad(p: *anyopaque, pan: u32, six: bool) !void {
    try reg(p, 0, 0x29, if (six) 0x80 else 0);
    for ([_]u32{ 0, 4, 8, 12 }) |slot_offset| {
        try upper(p, 0x30 + slot_offset, 1);
        try upper(p, 0x40 + slot_offset, 0);
        try upper(p, 0x50 + slot_offset, 31);
        try upper(p, 0x80 + slot_offset, 15);
    }
    try upper(p, 0xb0, 7);
    try upper(p, 0xb4, pan);
    try upper(p, 0xa4, 34);
    try upper(p, 0xa0, 105);
    try reg(p, 0, 0x28, 0xf4);
}
fn opnaPcm(p: *anyopaque, out: []u8, size: usize, end: u64) !void {
    var ne: usize = 0;
    var nf: usize = 0;
    var reached: u64 = 0;
    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(p, &.{}, 0, end, out.ptr, out.len / size, &ne, &nf, &reached));
    try t.expectEqual(out.len / size, nf);
    try t.expectEqual(end, reached);
}
test "YM2608 upper bank pan six channel gate and stereo invariant" {
    for ([_]u32{ 0x80, 0x40, 0xc0 }) |pan| {
        for ([_]bool{ false, true }) |six| {
            const a = sigma_ymfm_create(2608, 7987200, 48000, 1).?;
            defer sigma_ymfm_destroy(a);
            const b = sigma_ymfm_create(2608, 7987200, 48000, 2).?;
            defer sigma_ymfm_destroy(b);
            try opnaLoad(a, pan, six);
            try opnaLoad(b, pan, six);
            var stereo: [4800 * 4]u8 = undefined;
            var parts: [4800 * 12]u8 = undefined;
            try opnaPcm(a, &stereo, 4, 798720);
            try opnaPcm(b, &parts, 12, 798720);
            var active = [_]bool{ false, false };
            for (0..4800) |frame_index| {
                const ssg = std.mem.readInt(i32, parts[frame_index * 12 + 8 ..][0..4], .little);
                for (0..2) |side| {
                    const fm = std.mem.readInt(i32, parts[frame_index * 12 + side * 4 ..][0..4], .little);
                    const mixed = @max(-32768, @min(32767, @divTrunc(@as(i64, fm) + ssg, 2)));
                    const actual = std.mem.readInt(i16, stereo[frame_index * 4 + side * 2 ..][0..2], .little);
                    try t.expectEqual(mixed, @as(i64, actual));
                    active[side] = active[side] or actual != 0;
                }
            }
            try t.expectEqual(six and pan & 0x80 != 0, active[0]);
            try t.expectEqual(six and pan & 0x40 != 0, active[1]);
        }
    }
}
fn adpcmSetup(p: *anyopaque, load: bool) !void {
    try upper(p, 0, 1);
    try upper(p, 1, 0xc2);
    try upper(p, 2, 0);
    try upper(p, 3, 0);
    try upper(p, 4, 0);
    try upper(p, 5, 0);
    try upper(p, 9, 255);
    try upper(p, 10, 255);
    try upper(p, 11, 255);
    try upper(p, 12, 255);
    try upper(p, 13, 255);
    try upper(p, 0x10, 0);
    if (load) {
        try upper(p, 0, 0x60);
        for (0..32) |sample_index| try upper(p, 8, @intCast((sample_index * 37 + 19) % 256));
    }
    try upper(p, 0, 0xa0);
}
test "YM2608 rhythm and ADPCM memories survive reset" {
    const a = sigma_ymfm_create(2608, 7987200, 48000, 1).?;
    defer sigma_ymfm_destroy(a);
    const b = sigma_ymfm_create(2608, 7987200, 48000, 1).?;
    defer sigma_ymfm_destroy(b);
    var rom: [8192]u8 = undefined;
    for (&rom, 0..) |*byte, byte_index| byte.* = @truncate(byte_index * 37 + 23);
    var zero: [4800 * 4]u8 = undefined;
    var loaded: [4800 * 4]u8 = undefined;
    var again: [4800 * 4]u8 = undefined;
    try reg(a, 0, 0x11, 63);
    try reg(a, 0, 0x18, 0xdf);
    try reg(a, 0, 0x10, 1);
    try opnaPcm(a, &zero, 4, 798720);
    // Until a ROM is loaded the rhythm keys stay off: the output is silent.
    for (zero) |byte| try t.expectEqual(@as(u8, 0), byte);
    sigma_ymfm_reset(a);
    try reg(a, 0, 0x11, 63);
    try reg(a, 0, 0x18, 0xdf);
    try reg(a, 0, 0x10, 1);
    try opnaPcm(a, &again, 4, 798720);
    try t.expectEqualSlices(u8, &zero, &again);
    sigma_ymfm_reset(a);
    k.sigma_ymfm_rom(a, &rom);
    for (0..2) |pass| {
        if (pass != 0) sigma_ymfm_reset(a);
        try reg(a, 0, 0x11, 63);
        try reg(a, 0, 0x18, 0xdf);
        try reg(a, 0, 0x10, 1);
        try opnaPcm(a, if (pass == 0) &loaded else &again, 4, 798720);
    }
    try t.expect(!std.mem.eql(u8, &zero, &loaded));
    try t.expectEqualSlices(u8, &loaded, &again);
    sigma_ymfm_reset(a);
    try adpcmSetup(a, true);
    const extended = try bus(a, 0, 2, 0, true);
    try t.expect(extended & 0x20 != 0);
    try opnaPcm(a, &loaded, 4, 798720);
    var audible = false;
    for (loaded) |byte| audible = audible or byte != 0;
    try t.expect(audible);
    sigma_ymfm_reset(a);
    try adpcmSetup(a, false);
    try adpcmSetup(b, true);
    try opnaPcm(a, &again, 4, 798720);
    try opnaPcm(b, &zero, 4, 798720);
    try t.expectEqualSlices(u8, &loaded, &again);
    try t.expectEqualSlices(u8, &zero, &again);
}
test "YM2608 VM formats ROM validation ports and worker permissions" {
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    for ([_][3]i64{ .{ 2608, 1, 1 }, .{ 2608, 2, 2 }, .{ 2203, 2, 1 } }) |args| {
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_create, &.{ args[0], 7987200, 48000, args[1], args[2] }));
    }
    try call(m, .snd_chip_create, &.{ 2608, 7987200, 48000, 2, 1 });
    try t.expectEqual(@as(i64, 0), try m.pop());
    const id = try m.pop();
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_rom, &.{ 0, 8191, id }));
    try t.expectError(error.InvalidAddress, call(m, .snd_chip_rom, &.{ -1, 8192, id }));
    try call(m, .snd_chip_rom, &.{ -1, 0, 999 });
    try t.expectEqual(@as(i64, -521), try m.pop());
    try call(m, .snd_chip_write, &.{ 0, 3, 0, id });
    try t.expectEqual(@as(i64, 0), try m.pop());
    try call(m, .snd_chip_read, &.{ 2, 0, id });
    try t.expectEqual(@as(i64, 0), try m.pop());
    try create(m);
    _ = try m.pop();
    const old = try m.pop();
    try t.expectError(error.InvalidNumber, call(m, .snd_chip_rom, &.{ 0, 8192, old }));
    for ([_]i64{ 2, 3 }) |port_number| {
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_write, &.{ 0, port_number, 99, old }));
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_read, &.{ port_number, 99, old }));
    }
    try call(m, .snd_chip_time, &.{old});
    _ = try m.pop();
    try t.expectEqual(@as(i64, 0), try m.pop());
    const policy = @import("../core/task_policy.zig");
    try policy.checkBuiltin(m, .snd_chip_ym2608);
    try t.expectError(error.InvalidExecutionToken, policy.checkBuiltin(m, .snd_chip_rom));
}

test "YM2608 exact one second frame count both formats irregular RUNs" {
    for ([_]u32{ 1, 2 }) |format| {
        const a = sigma_ymfm_create(2608, 7987200, 48000, format).?;
        defer sigma_ymfm_destroy(a);
        const size: usize = if (format == 2) 12 else 4;
        const out = try t.allocator.alloc(u8, 48000 * size);
        defer t.allocator.free(out);
        const split = try t.allocator.alloc(u8, out.len);
        defer t.allocator.free(split);
        var ne: usize = 0;
        var nf: usize = 0;
        var reached: u64 = 0;
        _ = k.sigma_ymfm_run(a, &.{}, 0, 7987200, out.ptr, 48000, &ne, &nf, &reached);
        try t.expectEqual(@as(usize, 48000), nf);
        try t.expectEqual(@as(u64, 7987200), reached);
        sigma_ymfm_reset(a);
        var total: usize = 0;
        var i: usize = 0;
        while (total < 48000 or reached != 7987200) : (i += 1) {
            const end = @min(@as(u64, 7987200), k.sigma_ymfm_time(a) + 31 + (i * 97) % 3001);
            const cap = @min(48000 - total, 1 + (i * 43) % 127);
            _ = k.sigma_ymfm_run(a, &.{}, 0, end, split[total * size ..].ptr, cap, &ne, &nf, &reached);
            total += nf;
            try t.expect(i < 100000);
        }
        try t.expectEqual(@as(usize, 48000), total);
        try t.expectEqualSlices(u8, out, split);
    }
}
fn combinedOpna(p: *anyopaque) !void {
    try opnaLoad(p, 0xc0, true);
    for (writes) |entry| {
        if (entry[0] != 0) break;
        try reg(p, 0, @intCast(entry[1]), @intCast(entry[2]));
    }
    var rom: [8192]u8 = undefined;
    for (&rom, 0..) |*byte, byte_index| byte.* = @truncate(byte_index * 71 + 11);
    k.sigma_ymfm_rom(p, &rom);
    try reg(p, 0, 0x11, 63);
    try reg(p, 0, 0x18, 0xdf);
    try reg(p, 0, 0x10, 1);
    try adpcmSetup(p, true);
}
test "YM2608 combined load split tiny capacity mixed bus and FIFO atomicity" {
    for ([_]u32{ 1, 2 }) |format| {
        const a = sigma_ymfm_create(2608, 7987200, 48000, format).?;
        defer sigma_ymfm_destroy(a);
        const b = sigma_ymfm_create(2608, 7987200, 48000, format).?;
        defer sigma_ymfm_destroy(b);
        const size: usize = if (format == 1) 4 else 12;
        const whole = try t.allocator.alloc(u8, 4800 * size);
        defer t.allocator.free(whole);
        const split = try t.allocator.alloc(u8, whole.len);
        defer t.allocator.free(split);
        try combinedOpna(a);
        try opnaPcm(a, whole, size, 798720);
        for (0..3) |style| {
            sigma_ymfm_reset(b);
            try combinedOpna(b);
            var offset: usize = 0;
            var iteration: usize = 0;
            var reached: u64 = 0;
            while (offset < 4800 or reached != 798720) : (iteration += 1) {
                const end = if (style == 0) 798720 else @min(@as(u64, 798720), k.sigma_ymfm_time(b) + 79 + iteration % 2347);
                if (style == 2) {
                    _ = try bus(b, k.sigma_ymfm_time(b), 0, 14, false);
                    _ = try bus(b, k.sigma_ymfm_time(b), 1, 0, true);
                    try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_input(b, k.sigma_ymfm_time(b), 0, 255));
                }
                const cap = @min(4800 - offset, if (style == 0) ([_]usize{ 0, 1, 3 })[iteration % 3] else 127);
                var ne: usize = 0;
                var nf: usize = 0;
                try t.expectEqual(@as(c_int, 0), k.sigma_ymfm_run(b, &.{}, 0, end, split[offset * size ..].ptr, cap, &ne, &nf, &reached));
                offset += nf;
                try t.expect(iteration < 100000);
            }
            try t.expectEqualSlices(u8, whole, split);
            try sameState(a, b);
        }
        sigma_ymfm_reset(a);
        sigma_ymfm_reset(b);
        try combinedOpna(a);
        try combinedOpna(b);
        var value: u8 = 0;
        try t.expectEqual(@as(c_int, 2), k.sigma_ymfm_bus(a, 798720, 2, 0, 1, &value));
        try sameState(a, b);
        try opnaPcm(a, whole, size, 798720);
        try opnaPcm(b, split, size, 798720);
        try t.expectEqualSlices(u8, whole, split);
    }
}
test "YM2608 SSG is present equally on both stereo sides" {
    const p = sigma_ymfm_create(2608, 7987200, 48000, 1).?;
    defer sigma_ymfm_destroy(p);
    try reg(p, 0, 0, 80);
    try reg(p, 0, 7, 0x3e);
    try reg(p, 0, 8, 15);
    var pcm: [480 * 4]u8 = undefined;
    try opnaPcm(p, &pcm, 4, 79872);
    var nonzero = false;
    for (0..480) |frame_index| {
        const left = std.mem.readInt(i16, pcm[frame_index * 4 ..][0..2], .little);
        const right = std.mem.readInt(i16, pcm[frame_index * 4 + 2 ..][0..2], .little);
        try t.expectEqual(left, right);
        nonzero = nonzero or left != 0;
    }
    try t.expect(nonzero);
}

test "YM2608 RUN validates model-specific ranges and event ports before effects" {
    var output = support.Output{};
    const m = try support.createMachine(&output);
    defer support.destroyMachine(m);
    try m.interpretLine("CREATE OPNA-AREA 128 ALLOT OPNA-AREA");
    const base = try m.pop();
    const area = try m.memoryAddress(base, 128);
    for ([_]i64{ 1, 2 }) |format| {
        try call(m, .snd_chip_create, &.{ 2608, 7987200, 48000, if (format == 1) 2 else 1, format });
        _ = try m.pop();
        const id = try m.pop();
        const address: i64 = @intCast(m.memory.len - 3);
        try t.expectError(error.InvalidAddress, call(m, .snd_chip_run, &.{ base, 0, 0, address, 1, id }));
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ base, 1, 0, base + 1, 1, id }));
        var event: [32]u8 = undefined;
        record(&event, 0, 0, 4, 0);
        @memcpy(m.memory[area..][0..32], &event);
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ base, 1, 0, base + 64, 1, id }));
        record(&event, 0, 1, 2, 0);
        @memcpy(m.memory[area..][0..32], &event);
        try t.expectError(error.InvalidNumber, call(m, .snd_chip_run, &.{ base, 1, 0, base + 64, 1, id }));
        try call(m, .snd_chip_time, &.{id});
        _ = try m.pop();
        try t.expectEqual(@as(i64, 0), try m.pop());
    }
}
