"""修改这里的地图后重新运行脚本。# 墙，! 陷阱，S 起点，G 终点。"""
from pathlib import Path
from collections import deque

ROOT=Path(__file__).resolve().parents[1]
MAPS=[
    ["S...#.....",
     ".##.#.###.",
     ".!..#...#.",
     "###...#.#.",
     "...##.#...",
     ".#....##.G"],
    ["S.#...#...",
     "#.#.#.#.#.",
     "..#.#...#.",
     ".##.###.#.",
     "....!.#.#.",
     "#.###!..#G"],
    ["S..#...#..",
     "##.#.#.#..",
     "...#.#...#",
     ".###.#.#.#",
     "...#.#!#..",
     "!....#..!G"]
]

# 用广度优先搜索验证可达性，同时生成不踩陷阱的回归测试路径。
def route(rows):
    q=deque([(0,0,"")])
    seen={(0,0)}
    while q:
        x,y,path=q.popleft()
        if rows[y][x]=="G": return path
        for dx,dy,key in [(1,0,"R"),(0,1,"D"),(-1,0,"L"),(0,-1,"U")]:
            a,b=x+dx,y+dy
            if 0<=a<10 and 0<=b<6 and (a,b) not in seen and rows[b][a] not in "#!":
                seen.add((a,b))
                q.append((a,b,path+key))
    raise ValueError("关卡无解")

def save(name,data):
    (ROOT/name).write_text(data,encoding="utf8")

def build():
    lines=[]
    for level,rows in enumerate(MAPS):
        assert len(rows)==6 and all(len(s)==10 for s in rows)
        assert rows[0][0]=='S' and rows[5][9]=='G'
        print(level+1,route(rows))
        for y,s in enumerate(rows):
            codes={'.':'00','S':'00','#':'01','!':'10','G':'11'}
            bits='_'.join(codes[c] for c in reversed(s))
            lines.append(f"            5'd{8*level+y}: cells = 20'b{bits}; // {s}")
    save("rtl/maze/maze_tile.v","""`timescale 1ns/1ps
// tools/maze_maps.py 生成。每格两位，0 通道、1 墙、2 陷阱、3 终点。
module maze_tile(
    input [1:0] level,
    input [3:0] col, row,
    output reg [1:0] kind
);
    reg [19:0] cells;
    always @* begin
        case ({level,row[2:0]})
"""+"\n".join(lines)+"""
            default: cells = 20'h55555;
        endcase
        if (col>=10 || row>=6) kind=1;
        else kind=cells[col*2+:2];
    end
endmodule
""")
    save("android/src/MazeMaps.java","""package cn.gravitylab.step;

// 与 FPGA 共用 tools/maze_maps.py 生成的地图。
final class MazeMaps {
    static final String[][] LEVELS = {
"""+''.join('        {"'+'","'.join(rows)+'"},\n' for rows in MAPS)+"""    };
}
""")

if __name__=="__main__": build()



