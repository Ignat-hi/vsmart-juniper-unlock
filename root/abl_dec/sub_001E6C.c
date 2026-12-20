__int64 __fastcall sub_1E6C(unsigned __int8 *a1)
{
  __int64 v1; // x22
  unsigned __int64 v2; // x23
  unsigned __int64 v3; // x25
  _QWORD *v5; // x0
  __int64 v6; // x27
  _QWORD *v7; // x19
  _QWORD *v8; // x26
  __int64 v9; // x24
  __int64 v10; // x0
  __int64 v11; // x0
  __int64 v12; // x0
  __int64 v13; // x21
  char v14; // w0
  __int64 v15; // x0
  __int64 v16; // x22
  const char *v17; // x2
  __int64 v18; // x0
  __int64 v19; // x0
  __int64 v20; // x0
  __int64 v21; // x0
  __int64 v22; // x0
  __int64 *v23; // x28
  _QWORD *v24; // x25
  unsigned __int64 j; // x21
  __int64 v26; // x8
  unsigned int *v27; // x19
  _QWORD *v28; // x27
  _DWORD *v29; // x29
  _BYTE *v30; // x24
  _QWORD *v31; // x26
  unsigned __int8 *v32; // x22
  __int64 (__fastcall **v33)(__int64 *, _QWORD); // x8
  __int64 v34; // x0
  __int64 v35; // x0
  _BYTE *v36; // x0
  __int64 v37; // x0
  _QWORD *v38; // x0
  __int64 *v39; // x22
  unsigned __int64 v40; // x0
  __int64 *v41; // x29
  __int64 v42; // x0
  __int64 v43; // x0
  __int64 v44; // x0
  __int64 v45; // x0
  unsigned __int64 v46; // x8
  __int64 v47; // x0
  __int64 v48; // x0
  __int64 v49; // x0
  unsigned __int64 v50; // x8
  __int64 v51; // x0
  __int64 v52; // x0
  unsigned __int64 v53; // x8
  __int64 v54; // x0
  _QWORD *v55; // x8
  __int64 v56; // x25
  __int64 v57; // x0
  __int64 v58; // x0
  unsigned __int64 v59; // x8
  __int64 v60; // x9
  __int64 v61; // x0
  unsigned int v62; // w25
  char v63; // zf
  __int64 v64; // x0
  unsigned __int64 v65; // x8
  __int64 v66; // x9
  unsigned __int64 v67; // x8
  __int64 v68; // x9
  __int64 v69; // x0
  __int64 v70; // x0
  __int64 v71; // x25
  __int64 v72; // x0
  __int64 v73; // x0
  unsigned __int64 v74; // x8
  unsigned __int64 v75; // x9
  char v76; // w10
  __int64 v77; // x3
  __int64 v78; // x23
  unsigned __int64 i; // x26
  __int64 v80; // x0
  __int64 v81; // x0
  __int64 v82; // x25
  unsigned __int8 *v83; // x8
  unsigned __int64 v84; // x8
  __int64 v85; // x9
  __int64 v86; // x8
  unsigned __int64 v87; // x8
  __int64 v88; // x9
  __int64 v89; // x0
  int v90; // w8
  __int64 v91; // x0
  unsigned __int64 v92; // x8
  unsigned __int64 v93; // x9
  __int64 v94; // x3
  __int64 v95; // x0
  _QWORD *v96; // x22
  __int64 v97; // x0
  int v98; // w8
  __int64 v99; // x0
  __int64 v100; // x0
  __int64 v101; // x0
  __int64 v102; // x0
  __int64 v103; // x22
  __int64 v104; // x0
  __int64 v105; // x21
  __int64 v106; // x0
  int v107; // w8
  __int64 v108; // x0
  __int64 v109; // x0
  __int64 v110; // x0
  __int64 v112; // x23
  unsigned __int64 k; // x26
  unsigned __int64 v114; // x8
  __int64 v115; // x9
  __int64 v116; // x0
  __int64 *v117; // x0
  int v118; // w8
  char *v119; // x3
  __int64 v120; // x0
  int v121; // w8
  _QWORD *v122; // x9
  __int64 v123; // x0
  __int64 v124; // x0
  const char *v125; // x1
  __int64 v126; // x3
  __int64 v127; // x2
  __int64 v128; // x0
  int v129; // w8
  __int64 v130; // x0
  __int64 v131; // x0
  unsigned __int64 v132; // x11
  int v133; // w8
  int v134; // w9
  int v135; // w10
  int v136; // w13
  int v137; // w14
  int v138; // w8
  unsigned int v139; // w8
  __int64 v140; // x23
  __int64 v141; // x25
  unsigned __int64 m; // x26
  __int64 v143; // x0
  __int64 v144; // x0
  __int64 v145; // x0
  _QWORD *v146; // [xsp+8h] [xbp-118h]
  unsigned int *v147; // [xsp+10h] [xbp-110h]
  _QWORD *v148; // [xsp+18h] [xbp-108h]
  _DWORD *v149; // [xsp+20h] [xbp-100h]
  _QWORD *v150; // [xsp+28h] [xbp-F8h]
  _BYTE *v151; // [xsp+30h] [xbp-F0h]
  unsigned __int8 *v152; // [xsp+38h] [xbp-E8h]
  _QWORD *v153; // [xsp+40h] [xbp-E0h]
  unsigned __int64 v154; // [xsp+48h] [xbp-D8h]
  unsigned __int64 v155; // [xsp+50h] [xbp-D0h]
  __int64 v156; // [xsp+58h] [xbp-C8h]
  unsigned __int64 v157; // [xsp+70h] [xbp-B0h]
  __int64 *v158; // [xsp+78h] [xbp-A8h]
  unsigned __int64 v159; // [xsp+80h] [xbp-A0h]
  unsigned __int64 v160; // [xsp+80h] [xbp-A0h]
  _QWORD *v161; // [xsp+90h] [xbp-90h]
  __int64 v162; // [xsp+98h] [xbp-88h]
  __int64 v163; // [xsp+A0h] [xbp-80h]
  _QWORD *v164; // [xsp+A8h] [xbp-78h]
  __int64 *v165; // [xsp+B8h] [xbp-68h]

  v5 = (_QWORD *)sub_1370(a1);
  v6 = *v5;
  v7 = v5;
  v8 = (_QWORD *)(v6 - 8);
  *v5 -= 432LL;
  v9 = qword_571A8;
  *(_QWORD *)(v6 - 8) = qword_571A8;
  if ( a1 == nullptr )
  {
    v11 = sub_286C4(v5);
    v2 = 0x8000000000000002uLL;
    if ( (_BYTE)v11 == 0 )
      goto LABEL_261;
    v11 = sub_37A0();
    if ( (_BYTE)v11 == 0 )
      goto LABEL_261;
    goto LABEL_9;
  }
  if ( *a1 != 0 )
  {
    *(_WORD *)(v6 - 16) = 0;
    v10 = v6 - 16;
    *(_WORD *)(v10 + 4) = 0;
    *(_WORD *)(v10 + 2) = 0;
    if ( sub_21670() != 0 )
    {
      v11 = sub_37E4();
      if ( (_BYTE)v11 == 0 )
        goto LABEL_261;
      v11 = sub_37A0();
      if ( (_BYTE)v11 == 0 )
        goto LABEL_261;
      goto LABEL_6;
    }
    v18 = sub_20768(v6 - 16);
    if ( (_BYTE)v18 != 0 )
    {
      v11 = sub_286C4(v18);
      if ( (_BYTE)v11 != 0 )
      {
        v11 = sub_37A0();
        if ( (_BYTE)v11 != 0 )
          v11 = sub_37A8();
      }
      v2 = 0x8000000000000001uLL;
      goto LABEL_261;
    }
    v43 = sub_118F8(v18);
    if ( (_BYTE)v43 != 0 && a1[1] != 0 )
    {
      if ( (unsigned __int8)sub_286C4(v43) != 0 && (unsigned __int8)sub_37C8() != 0 )
        sub_3894();
      v44 = sub_3934("r");
      v45 = sub_3924(v44);
      if ( v46 >= 0x13 )
        v45 = sub_3840(v45);
      if ( v3 >= 0x13 )
        sub_385C(v45);
      sub_393C();
    }
    else
    {
      if ( (unsigned __int8)sub_286C4(v43) != 0 && (unsigned __int8)sub_37C8() != 0 )
        sub_3894();
      v48 = sub_3934("b");
      v49 = sub_3924(v48);
      if ( v50 >= 0xB )
        v49 = sub_3840(v49);
      if ( v3 >= 0xB )
        sub_385C(v49);
      if ( sub_393C() != 0 )
      {
        v11 = sub_37E4();
        if ( (_BYTE)v11 == 0 )
          goto LABEL_261;
        v11 = sub_37A0();
        if ( (_BYTE)v11 == 0 )
          goto LABEL_261;
LABEL_6:
        v12 = sub_3910();
        v11 = sub_380C(v12);
        goto LABEL_261;
      }
    }
    v51 = sub_3934(v6 - 16);
    v52 = sub_3924(v51);
    if ( v53 >= 7 )
      v52 = sub_3840(v52);
    if ( v3 >= 7 )
      sub_3830(v52);
    v20 = sub_28D84(v1, 36, v6 - 16, v2);
    if ( v20 != 0 )
    {
      v11 = sub_37E4();
      if ( (_BYTE)v11 == 0 )
        goto LABEL_261;
      v11 = sub_37A0();
      if ( (_BYTE)v11 == 0 )
        goto LABEL_261;
      goto LABEL_6;
    }
  }
  else
  {
    v13 = a1[1];
    v14 = sub_286C4(v5);
    if ( (_DWORD)v13 != 0 )
    {
      if ( v14 != 0 && (unsigned __int8)sub_37C8() != 0 )
        sub_3894();
      v15 = sub_389C("r");
      v16 = v15;
      v2 = 2 * v15;
      if ( (unsigned __int64)(2 * v15 + 2) >= 0x13 )
        v15 = ((__int64 (*)(void))sub_3840)();
      if ( v2 >= 0x13 )
        sub_385C(v15);
      v17 = "r";
    }
    else
    {
      if ( v14 != 0 && (unsigned __int8)sub_37C8() != 0 )
        sub_3894();
      v19 = sub_389C("b");
      v16 = v19;
      v2 = 2 * v19;
      if ( (unsigned __int64)(2 * v19 + 2) >= 0xB )
        v19 = ((__int64 (*)(void))sub_3840)();
      if ( v2 >= 0xB )
        sub_385C(v19);
      v17 = "b";
    }
    v20 = sub_28B60(v13, 36, v17, v16);
  }
  v162 = v9;
  v21 = sub_286C4(v20);
  if ( (_BYTE)v21 != 0 )
  {
    v21 = sub_37B8();
    if ( (_BYTE)v21 != 0 )
      v21 = sub_2824C(
              0x400000,
              "MultiSlot %a, partition name %s\n",
              *(double *)&qword_448E0[2 * *a1 + 1],
              (const char *)a1 + 4);
  }
  v164 = (_QWORD *)(v6 - 8);
  v161 = v7;
  if ( (unsigned __int8)sub_286C4(v21) != 0 && (unsigned __int8)sub_37B8() != 0 )
    sub_2824C(0x400000, "AVB version %d\n", 2);
  v158 = (__int64 *)(v6 - 392);
  v159 = v6 - 316;
  *(_QWORD *)(v6 - 392) = 0;
  sub_40B90(v6 - 316);
  v22 = sub_228A8();
  *(_QWORD *)(v6 - 232) = 0;
  *(_QWORD *)(v6 - 224) = 0;
  *(_QWORD *)(v6 - 248) = 0;
  *(_QWORD *)(v6 - 240) = 0;
  *(_QWORD *)(v6 - 256) = 0;
  *(_QWORD *)(v6 - 264) = 0;
  *(_QWORD *)(v6 - 272) = 0;
  v23 = (__int64 *)(v6 - 420);
  *(_QWORD *)(v6 - 280) = 0;
  v24 = (_QWORD *)(v6 - 400);
  v156 = v6 - 320;
  j = v6 - 408;
  *(_DWORD *)(v6 - 320) = 0;
  v26 = v6;
  v27 = (unsigned int *)(v6 - 328);
  *(_DWORD *)(v6 - 420) = 0;
  v28 = (_QWORD *)(v6 - 336);
  *v24 = 0;
  v29 = (_DWORD *)(v26 - 344);
  v163 = v26;
  v30 = (_BYTE *)(v26 - 352);
  *(_QWORD *)j = 0;
  v31 = (_QWORD *)(v26 - 416);
  *(_QWORD *)v27 = 0;
  v32 = (unsigned __int8 *)(v26 - 424);
  *v28 = 0;
  *(_QWORD *)(v26 - 344) = 0;
  *(_QWORD *)(v26 - 352) = 0;
  *(_QWORD *)(v26 - 416) = 0;
  *(_BYTE *)(v26 - 424) = 0;
  v33 = (__int64 (__fastcall **)(__int64 *, _QWORD))off_6B330;
  v157 = v22;
  *((_DWORD *)a1 + 234) = 3;
  if ( v33[40](qword_55FC0, 0) == 0 )
  {
    v2 = v159;
    v155 = j;
    v165 = v23;
    v149 = v29;
    v150 = v28;
    v152 = v32;
    v153 = v24;
    v148 = v31;
    v151 = v30;
    v36 = (_BYTE *)sub_1D14(2048);
    *((_QWORD *)a1 + 118) = v36;
    if ( v36 == nullptr )
    {
      v47 = sub_286C4(0);
      v6 = v163;
      v8 = v164;
      v7 = v161;
      if ( (_BYTE)v47 != 0 )
      {
        v47 = sub_37A0();
        if ( (_BYTE)v47 != 0 )
          v47 = sub_37A8();
      }
      v9 = v162;
      if ( (unsigned __int8)sub_386C(v47) == 0 || (unsigned __int8)sub_37A0() == 0 )
        goto LABEL_226;
LABEL_45:
      v35 = sub_37D0();
      sub_380C(v35);
      goto LABEL_226;
    }
    v147 = v27;
    *((_QWORD *)a1 + 119) = 2048;
    *v36 = 0;
    v37 = sub_8A24(2064);
    v6 = v163;
    v8 = v164;
    v7 = v161;
    j = v37;
    if ( v37 != 0 )
    {
      v38 = sub_B738(v37);
      v9 = v162;
      v39 = v158;
      if ( v38 != nullptr )
      {
        v146 = v38;
        *(_BYTE *)(j + 1) = *a1;
        if ( *a1 != 0 )
        {
          sub_2A020(a1 + 4, v159);
          v40 = sub_2A398(v159);
          v41 = v23;
          if ( v40 + 1 >= 0x25 )
          {
            sub_3878();
          }
          else if ( v40 <= 3 )
          {
            v154 = j;
            j = 0x8000000000000009uLL;
            v42 = sub_286C4(v40);
            v2 = 0x8000000000000002uLL;
            if ( (_BYTE)v42 == 0 )
              goto LABEL_55;
            v42 = sub_37A0();
            if ( (_BYTE)v42 == 0 )
              goto LABEL_55;
            goto LABEL_54;
          }
          v56 = sub_2A398(v159);
          if ( (unsigned __int64)(v56 + 1) >= 0x25 )
            sub_3878();
          v23 = (__int64 *)(v163 + v56 - 318);
        }
        else
        {
          v41 = v23;
          v23 = &qword_44940;
        }
        v57 = sub_91FC();
        if ( (_BYTE)v57 != 0 )
        {
          v57 = sub_9254();
          if ( v57 != 0 )
          {
            if ( (unsigned __int8)sub_37E4() != 0 && (unsigned __int8)sub_37A0() != 0 )
              sub_3850();
            goto LABEL_226;
          }
        }
        v58 = sub_286C4(v57);
        if ( (_BYTE)v58 != 0 )
        {
          v58 = sub_37B8();
          if ( (_BYTE)v58 != 0 )
            v58 = sub_2824C(
                    0x400000,
                    "Slot: %a, allow verification error: %a\n",
                    *(double *)&v23,
                    *(double *)&qword_448E0[2 * (unsigned __int8)v157 + 1]);
        }
        v2 = v155;
        v154 = j;
        if ( (*a1 == 0 || (_BYTE)(v58 = sub_118F8(v58)) != 0) && a1[1] != 0 )
        {
          v59 = 0;
          do
          {
            if ( v59 > 7 )
              goto LABEL_119;
            v58 = sub_38FC(v58);
          }
          while ( v60 != 0 );
          *(_QWORD *)(v163 + 8 * v59 - 288) = "recovery";
LABEL_119:
          j = (unsigned __int8)v157;
          v61 = sub_4BF8(v146);
          v62 = v61;
          if ( (_BYTE)v157 != 0 )
          {
            if ( (unsigned int)v61 <= 5 )
            {
              v61 = ((__int64 (*)(void))sub_38D0)();
              if ( !v63 )
              {
                v61 = sub_286C4(v61);
                if ( (_BYTE)v61 != 0 )
                {
                  v61 = sub_37B8();
                  if ( (_BYTE)v61 != 0 )
                  {
                    v64 = sub_6EAC(v62);
                    v61 = sub_38BC(v64);
                  }
                }
                goto LABEL_151;
              }
            }
          }
          else if ( (_DWORD)v61 == 0 )
          {
LABEL_151:
            j = *v158;
            if ( *v158 == 0 )
              goto LABEL_198;
            v78 = 0;
            for ( i = 0; i < *(_QWORD *)(j + 32); ++i )
            {
              v61 = sub_84E0(*(_QWORD *)(*(_QWORD *)(j + 24) + v78), "recovery");
              if ( (_DWORD)v61 == 0 )
              {
                v83 = *(unsigned __int8 **)(*(_QWORD *)(j + 24) + v78 + 8);
                j = (unsigned __int16)(v83[40] | (v83[41] << 8)) | ((unsigned __int16)(v83[42] | (v83[43] << 8)) << 16);
                goto LABEL_167;
              }
              v78 += 24;
            }
            j = 0;
LABEL_167:
            v61 = sub_286C4(v61);
            v8 = v164;
            v41 = v165;
            v2 = v155;
            if ( (_BYTE)v61 != 0 )
            {
              v61 = sub_37B8();
              if ( (_BYTE)v61 != 0 )
                v61 = sub_2824C(0x400000, "Recovery HeaderVersion %d \n", (unsigned __int8)j);
            }
            if ( (_BYTE)j != 0 )
            {
              v160 = 1;
              goto LABEL_191;
            }
            v87 = 0;
            do
            {
              if ( v87 > 7 )
                goto LABEL_186;
              v61 = sub_38FC(v61);
            }
            while ( v88 != 0 );
            sub_38E4(v61);
LABEL_186:
            if ( *v158 != 0 )
              sub_6DD0(*v158);
            v86 = 2;
            goto LABEL_189;
          }
          v72 = sub_286C4(v61);
          if ( (_BYTE)v72 != 0 )
          {
            v72 = sub_37A0();
            if ( (_BYTE)v72 != 0 )
            {
              v73 = sub_38A4();
              if ( v76 != 0 )
                j = v75;
              else
                j = v74;
              v77 = sub_6EAC(v73);
              v72 = sub_2824C(0x80000000LL, "ERROR: Device State %a,AvbSlotVerify returned %a\n", j, v77);
            }
          }
          goto LABEL_206;
        }
        v65 = *((_QWORD *)a1 + 115);
        if ( v65 != 0 )
        {
          v160 = 1;
        }
        else
        {
          v160 = 2;
          do
          {
            if ( v65 > 7 )
              goto LABEL_131;
            v58 = sub_38FC(v58);
          }
          while ( v66 != 0 );
          v160 = 2;
          *(_QWORD *)(v163 + 8 * v65 - 288) = "boot";
        }
LABEL_131:
        v67 = 0;
        do
        {
          if ( v67 > 7 )
            goto LABEL_135;
          v58 = sub_38FC(v58);
        }
        while ( v68 != 0 );
        v58 = sub_38E4(v58);
LABEL_135:
        v69 = sub_24EA0(v58);
        if ( (_BYTE)v69 != 0 )
        {
          v70 = sub_29B34(L"vm-linux");
          v71 = v70;
          j = 2 * v70;
          if ( (unsigned __int64)(2 * v70 + 2) >= 0x13 )
            v70 = sub_3840(v70);
          if ( j >= 0x13 )
            sub_385C(v70);
          if ( sub_28B60(v163 - 80, 36, L"vm-linux", v71) != 0 )
          {
            if ( (unsigned __int8)sub_37E4() == 0 || (unsigned __int8)sub_37A0() == 0 )
              goto LABEL_226;
            goto LABEL_45;
          }
          if ( *a1 != 0 )
          {
            v80 = sub_1E0F8();
            *(_DWORD *)(v163 - 88) = v80;
            *(_WORD *)(v163 - 84) = WORD2(v80);
            v81 = sub_29B34(v163 - 88);
            v82 = v81;
            j = 2 * v81;
            if ( (unsigned __int64)(2 * v81 + 2) >= 7 )
              v81 = sub_3840(v81);
            if ( j >= 7 )
              sub_3830(v81);
            if ( sub_28D84(v163 - 80, 36, v163 - 88, v82) != 0 )
            {
              if ( (unsigned __int8)sub_37E4() == 0 || (unsigned __int8)sub_37A0() == 0 )
                goto LABEL_226;
              goto LABEL_45;
            }
          }
          v69 = sub_1E9B8(v163 - 80);
          v41 = v165;
          v2 = v155;
          if ( (_DWORD)v69 != -1 && (int)v69 <= 127 )
          {
            v84 = 0;
            do
            {
              if ( v84 > 7 )
                goto LABEL_178;
              v69 = sub_38FC(v69);
            }
            while ( v85 != 0 );
            *(_QWORD *)(v163 + 8 * v84 - 288) = "vm-linux";
LABEL_178:
            v86 = v160 + 1;
LABEL_189:
            v160 = v86;
LABEL_190:
            v61 = sub_4BF8(v146);
            v62 = v61;
LABEL_191:
            if ( *v158 != 0 )
            {
              j = v157;
              if ( (_BYTE)v157 != 0 )
              {
                if ( v62 <= 5 )
                {
                  v61 = sub_38D0(v61);
                  if ( !v63 )
                  {
                    v61 = sub_286C4(v61);
                    if ( (_BYTE)v61 != 0 )
                    {
                      v61 = sub_37B8();
                      if ( (_BYTE)v61 != 0 )
                      {
                        v89 = sub_6EAC(v62);
                        v61 = sub_38BC(v89);
                      }
                    }
LABEL_263:
                    for ( j = 0; j < v160; ++j )
                    {
                      v61 = sub_286C4(v61);
                      if ( (_BYTE)v61 != 0 )
                      {
                        v61 = sub_37B8();
                        if ( (_BYTE)v61 != 0 )
                          v61 = sub_2824C(0x400000, "Requested Partition: %a\n", *(double *)(v163 + 8 * j - 280));
                      }
                      v112 = 0;
                      for ( k = 0; ; ++k )
                      {
                        if ( k >= *(_QWORD *)(*v158 + 32) )
                          goto LABEL_276;
                        if ( (unsigned __int8)sub_286C4(v61) != 0 && (unsigned __int8)sub_37B8() != 0 )
                          sub_2824C(0x400000, "Loaded Partition: %a\n", *(double *)(*(_QWORD *)(*v158 + 24) + v112));
                        v23 = *(__int64 **)(*(_QWORD *)(*v158 + 24) + v112);
                        sub_2A398(v23);
                        v61 = sub_2A56C();
                        if ( v61 == 0 )
                          break;
                        v41 = v165;
                        v112 += 24;
                      }
                      v114 = *((_QWORD *)a1 + 115);
                      v41 = v165;
                      if ( v114 >= 0x20 )
                      {
                        v72 = sub_286C4(0);
                        v8 = v164;
                        if ( (_BYTE)v72 != 0 )
                        {
                          v72 = sub_37A0();
                          if ( (_BYTE)v72 != 0 )
                            v72 = sub_2824C(
                                    0x80000000LL,
                                    "NumLoadedPartition(%d) too large max images(%d)\n",
                                    *((_QWORD *)a1 + 115),
                                    32);
                        }
                        goto LABEL_206;
                      }
                      v115 = *v158;
                      *(_QWORD *)&a1[24 * v114 + 152] = *(_QWORD *)(*(_QWORD *)(*v158 + 24) + v112);
                      *(_QWORD *)&a1[24 * *((_QWORD *)a1 + 115) + 160] = *(_QWORD *)(*(_QWORD *)(v115 + 24) + v112 + 8);
                      *(_QWORD *)&a1[24 * (*((_QWORD *)a1 + 115))++ + 168] = *(_QWORD *)(*(_QWORD *)(v115 + 24)
                                                                                       + v112
                                                                                       + 16);
LABEL_276:
                      v8 = v164;
                      v2 = v155;
                    }
                    j = *((_QWORD *)a1 + 115);
                    v116 = sub_286C4(v61);
                    if ( j < v160 )
                    {
                      if ( (_BYTE)v116 != 0 )
                      {
                        v116 = sub_37A0();
                        if ( (_BYTE)v116 != 0 )
                          v116 = sub_2824C(
                                   0x80000000LL,
                                   "ERROR: AvbSlotVerify slot data error: num of loaded partitions %d, requested %d\n",
                                   *((_QWORD *)a1 + 115),
                                   v160);
                      }
                      sub_3888(v116);
                      v2 = 0x8000000000000001uLL;
                      goto LABEL_207;
                    }
                    if ( (_BYTE)v116 != 0 && (unsigned __int8)sub_37B8() != 0 )
                      sub_2824C(0x400000, "Total loaded partition %d\n", *((_QWORD *)a1 + 115));
                    v117 = (__int64 *)sub_8A24(16);
                    j = (unsigned __int64)v153;
                    if ( v117 == nullptr )
                    {
                      v42 = sub_386C(0);
                      if ( (_BYTE)v42 != 0 )
                      {
                        v42 = sub_37A0();
                        if ( (_BYTE)v42 == 0 )
                          goto LABEL_55;
LABEL_54:
                        v42 = sub_37A8();
                      }
LABEL_55:
                      sub_3888(v42);
LABEL_207:
                      v55 = v146;
                      goto LABEL_208;
                    }
                    v23 = v117;
                    *v117 = (__int64)v146;
                    v117[1] = *v158;
                    v118 = *a1;
                    *((_QWORD *)a1 + 120) = v117;
                    if ( v118 != 0 && (unsigned __int8)sub_118F8(v117) == 0 )
                    {
                      v119 = "boot";
                    }
                    else if ( a1[1] != 0 )
                    {
                      v119 = "recovery";
                    }
                    else
                    {
                      v119 = "boot";
                    }
                    if ( sub_11808(a1, v153, v2, v119) != 0 )
                    {
                      if ( (unsigned __int8)sub_37E4() != 0 && (unsigned __int8)sub_37A0() != 0 )
                      {
                        v120 = sub_37D0();
                        sub_380C(v120);
                      }
LABEL_307:
                      j = (unsigned __int64)v23;
                      goto LABEL_207;
                    }
                    if ( sub_11C68(*v153, 4096, v41, v156, a1[1]) != 0 )
                    {
                      if ( (unsigned __int8)sub_37E4() != 0 )
                      {
                        if ( (unsigned __int8)sub_37A0() != 0 )
                          sub_3850();
                        goto LABEL_334;
                      }
                      goto LABEL_307;
                    }
                    if ( (_BYTE)v157 != 0 )
                    {
                      v121 = 1;
                    }
                    else if ( *(_BYTE *)v154 != 0 )
                    {
                      v121 = 2;
                    }
                    else
                    {
                      v121 = 0;
                    }
                    v122 = *((_QWORD **)a1 + 116);
                    *((_DWORD *)a1 + 234) = v121;
                    if ( *v122 < 0x10002u )
                      goto LABEL_322;
                    if ( sub_3700(a1, " androidboot.verifiedbootstate=") != 0 )
                    {
                      v123 = sub_37E4();
                      if ( (_BYTE)v123 != 0 )
                      {
                        v123 = sub_37A0();
                        if ( (_BYTE)v123 != 0 )
                          v123 = sub_2824C(
                                   0x80000000LL,
                                   "Err: line:%d %a() status: %r\n",
                                   123,
                                   "AppendVBCommonCmdLine",
                                   v2);
                      }
                      goto LABEL_331;
                    }
                    if ( sub_3700(a1, qword_44900[2 * *((int *)a1 + 234) + 1]) != 0 )
                    {
                      v123 = sub_37E4();
                      if ( (_BYTE)v123 == 0 )
                        goto LABEL_331;
                      v123 = sub_37A0();
                      if ( (_BYTE)v123 == 0 )
                        goto LABEL_331;
                      v124 = sub_3818();
                      v127 = 124;
                    }
                    else
                    {
LABEL_322:
                      if ( sub_3700(a1, " androidboot.keymaster=1") != 0 )
                      {
                        v123 = sub_37E4();
                        if ( (_BYTE)v123 == 0 )
                          goto LABEL_331;
                        v123 = sub_37A0();
                        if ( (_BYTE)v123 == 0 )
                          goto LABEL_331;
                        v124 = sub_3818();
                        v127 = 126;
                      }
                      else
                      {
                        if ( sub_3700(a1, " ") == 0 )
                        {
                          if ( sub_3700(a1, *(_QWORD *)(*v158 + 40)) != 0 )
                          {
                            if ( (unsigned __int8)sub_37E4() != 0 && (unsigned __int8)sub_37A0() != 0 )
                              goto LABEL_333;
                            goto LABEL_334;
                          }
                          v129 = *((_DWORD *)a1 + 234);
                          *v151 = v157;
                          *(_DWORD *)(v163 - 348) = v129;
                          *v149 = *(_QWORD *)(v154 + 8);
                          *v150 = v154 + 16;
                          v130 = sub_413C(v152);
                          v131 = sub_37C0(v130);
                          if ( v161 != nullptr )
                          {
                            v2 = (unsigned __int64)v161;
                            if ( (_BYTE)v131 != 0 && (unsigned __int8)sub_37A0() != 0 )
                              goto LABEL_333;
                            goto LABEL_334;
                          }
                          if ( (_BYTE)v131 != 0 )
                          {
                            v131 = sub_37B8();
                            if ( (_BYTE)v131 != 0 )
                              v131 = sub_2824C(0x400000, "DateSupport: %d\n", *v152);
                          }
                          if ( *v152 == 0
                            || (v131 = sub_48F0(
                                         *(_QWORD *)(*(_QWORD *)(*v158 + 8) + 8LL),
                                         *(_QWORD *)(*(_QWORD *)(*v158 + 8) + 16LL),
                                         "com.android.build.boot.security_patch",
                                         0,
                                         v148)) == 0
                            || *v148 != 10 )
                          {
                            sub_37EC(v131);
                            *(_DWORD *)(v163 - 324) = v139 & 0x7FF;
                            goto LABEL_364;
                          }
                          v132 = 0;
                          v133 = 0;
                          v134 = 0;
                          v135 = 0;
                          v136 = 0;
                          while ( 1 )
                          {
                            if ( v132 > 9 )
                            {
                              v138 = v134 | (v133 << 11) | (16 * v135 - 32000);
                              goto LABEL_363;
                            }
                            v137 = *(char *)(v131 + v132);
                            if ( v137 == 45 )
                            {
                              ++v136;
                            }
                            else if ( v136 != 0 )
                            {
                              if ( v136 == 1 )
                              {
                                v134 = v137 + 10 * v134 - 48;
                              }
                              else
                              {
                                if ( v136 != 2 )
                                {
                                  v138 = -1;
LABEL_363:
                                  *(_DWORD *)(v163 - 324) = v138;
                                  sub_37EC(v131);
LABEL_364:
                                  *v147 = v139 >> 11;
                                  if ( sub_3B54(v151) != 0 )
                                  {
                                    if ( (unsigned __int8)sub_37E4() != 0 && (unsigned __int8)sub_37A0() != 0 )
                                    {
LABEL_333:
                                      v128 = sub_37D0();
                                      sub_380C(v128);
                                    }
LABEL_334:
                                    v8 = v164;
                                    v55 = v146;
                                    j = (unsigned __int64)v23;
                                    v7 = v161;
                                    v9 = v162;
                                    v39 = v158;
                                    v6 = v163;
LABEL_208:
                                    v95 = *v39;
                                    if ( *v39 != 0 )
                                    {
                                      v96 = v55;
                                      sub_6DD0(v95);
                                      v55 = v96;
                                    }
                                    if ( v55 != nullptr )
LABEL_211:
                                      sub_B7E0(v55);
                                    v97 = v154;
                                    if ( v154 != 0 )
                                      v97 = sub_8688(v154);
                                    if ( j != 0 )
                                      v97 = sub_8688(v23);
                                    v98 = *a1;
                                    *((_DWORD *)a1 + 234) = 3;
                                    if ( v98 != 0 )
                                    {
                                      v99 = sub_21380();
                                      v100 = sub_286C4(v99);
                                      if ( (_BYTE)v100 != 0 )
                                      {
                                        v100 = sub_286F0(2);
                                        if ( (_BYTE)v100 != 0 )
                                          v100 = sub_2824C(2, "No bootable slots found enter fastboot mode\n");
                                      }
                                    }
                                    else
                                    {
                                      v100 = sub_286C4(v97);
                                      if ( (_BYTE)v100 != 0 )
                                      {
                                        v100 = sub_286F0(2);
                                        if ( (_BYTE)v100 != 0 )
                                          v100 = sub_2824C(2, "Non Multi-slot: Unbootable entering fastboot mode\n");
                                      }
                                    }
                                  }
                                  else
                                  {
                                    v140 = *v158;
                                    j = v163 - 216;
                                    sub_4318(v163 - 216);
                                    v141 = 0;
                                    for ( m = 0; m < *(_QWORD *)(v140 + 16); ++m )
                                    {
                                      sub_4400(j);
                                      v141 += 32;
                                    }
                                    v143 = sub_449C(j);
                                    sub_84CC(v163 - 384, v143, 32);
                                    v144 = sub_3F8C(v163 - 384, 32);
                                    v100 = sub_37C0(v144);
                                    if ( (_BYTE)v100 != 0 && (_BYTE)(v100 = sub_37C8()) != 0 )
                                    {
                                      v100 = sub_2824C(
                                               64,
                                               "VB2: Authenticate complete! boot state is: %a\n",
                                               *(double *)&qword_44900[2 * *((int *)a1 + 234) + 1]);
                                      v6 = v163;
                                      v8 = v164;
                                      v7 = v161;
                                      v9 = v162;
                                    }
                                    else
                                    {
                                      v8 = v164;
                                      v7 = v161;
                                      v9 = v162;
                                      v6 = v163;
                                    }
                                    v2 = 0;
                                  }
                                  if ( (unsigned __int8)sub_286C4(v100) != 0 && (unsigned __int8)sub_37C8() != 0 )
                                    sub_2824C(
                                      64,
                                      "VB2: boot state: %a(%d)\n",
                                      *(double *)&qword_44900[2 * *((int *)a1 + 234) + 1],
                                      *((_DWORD *)a1 + 234));
                                  goto LABEL_226;
                                }
                                v133 = v137 + 10 * v133 - 48;
                              }
                            }
                            else
                            {
                              v135 = v137 + 10 * v135 - 48;
                            }
                            ++v132;
                          }
                        }
                        v123 = sub_37E4();
                        if ( (_BYTE)v123 == 0 || (_BYTE)(v123 = sub_37A0()) == 0 )
                        {
LABEL_331:
                          if ( (unsigned __int8)sub_286C4(v123) != 0 && (unsigned __int8)sub_37A0() != 0 )
                            goto LABEL_333;
                          goto LABEL_334;
                        }
                        v124 = sub_3818();
                        v127 = 127;
                      }
                    }
                    v123 = sub_2824C(v124, v125, v127, v126, v2);
                    goto LABEL_331;
                  }
                }
              }
              else if ( v62 == 0 )
              {
                goto LABEL_263;
              }
              v72 = sub_286C4(v61);
              if ( (_BYTE)v72 != 0 )
              {
                v72 = sub_37A0();
                if ( (_BYTE)v72 != 0 )
                {
                  v91 = sub_38A4();
                  if ( (_BYTE)v157 != 0 )
                    j = v93;
                  else
                    j = v92;
                  v94 = sub_6EAC(v91);
                  v72 = sub_2824C(0x80000000LL, "ERROR: Device State %a, AvbSlotVerify returned %a\n", j, v94);
                }
              }
LABEL_206:
              sub_3888(v72);
              v2 = 0x8000000000000001uLL;
              *((_DWORD *)a1 + 234) = 3;
              goto LABEL_207;
            }
LABEL_198:
            sub_3888(v61);
            *((_DWORD *)a1 + 234) = v90;
            v2 = 0x8000000000000001uLL;
            v55 = v146;
            goto LABEL_211;
          }
        }
        if ( (unsigned __int8)sub_286C4(v69) != 0 && (unsigned __int8)sub_37B8() != 0 )
          sub_37B0();
        goto LABEL_190;
      }
      v54 = sub_386C(0);
      v154 = j;
      if ( (_BYTE)v54 == 0 || (_BYTE)(v54 = sub_37A0()) == 0 )
      {
LABEL_98:
        sub_3888(v54);
        goto LABEL_208;
      }
    }
    else
    {
      v54 = sub_386C(0);
      v9 = v162;
      v39 = v158;
      v154 = 0;
      if ( (_BYTE)v54 == 0 )
        goto LABEL_98;
      v54 = sub_37A0();
      if ( (_BYTE)v54 == 0 )
        goto LABEL_98;
    }
    v54 = sub_37A8();
    goto LABEL_98;
  }
  v34 = sub_37E4();
  if ( (_BYTE)v34 != 0 )
  {
    v34 = sub_37A0();
    if ( (_BYTE)v34 != 0 )
      v34 = sub_3850();
  }
  v8 = v164;
  v7 = v161;
  v6 = v163;
  if ( (unsigned __int8)sub_286C4(v34) == 0 )
  {
    v9 = v162;
    goto LABEL_226;
  }
  v9 = v162;
  if ( (unsigned __int8)sub_37A0() != 0 )
    goto LABEL_45;
LABEL_226:
  v101 = sub_228A8();
  if ( v2 != 0 && (_BYTE)v101 != 0 )
  {
    v11 = sub_286C4(v101);
    if ( (_BYTE)v11 != 0 )
    {
      v11 = sub_37A0();
      if ( (_BYTE)v11 != 0 )
        v11 = sub_3850();
    }
    goto LABEL_261;
  }
  *(_QWORD *)(v6 - 16) = 0;
  v102 = sub_389C("b");
  v103 = v102;
  if ( (unsigned __int64)(2 * v102 + 2) >= 0xB )
    sub_3840(v102);
  v104 = sub_29CF4(j, "b", v103);
  if ( v104 == 0 )
  {
    v104 = sub_1B660(v6 - 16, 8);
    if ( v104 != 0 )
    {
      v105 = v104;
      v104 = sub_286C4(v104);
      if ( (_BYTE)v104 != 0 )
      {
        v104 = sub_37B8();
        if ( (_BYTE)v104 != 0 )
          v104 = sub_2824C(0x400000, "No Ffbm cookie found, ignore: %r\n", v105);
      }
      *(_BYTE *)(v6 - 16) = 0;
    }
  }
  v106 = sub_286C4(v104);
  if ( (_BYTE)v106 != 0 )
  {
    v106 = sub_37B8();
    if ( (_BYTE)v106 != 0 )
      v106 = sub_2824C(0x400000, "Boot State is : %d\n", *((_DWORD *)a1 + 234));
  }
  v107 = *((_DWORD *)a1 + 234);
  if ( v107 == 2 )
  {
    v110 = sub_1E070(0);
    if ( v110 != 0 )
    {
      if ( (unsigned __int8)sub_286C4(v110) != 0 && (unsigned __int8)sub_37C8() != 0 )
        sub_3894();
      v106 = sub_30934(5000000);
    }
    else
    {
      v106 = sub_1CA68();
    }
  }
  else if ( v107 == 3 )
  {
    v108 = sub_1E070(2);
    if ( v108 != 0 && (unsigned __int8)sub_286C4(v108) != 0 && (unsigned __int8)sub_37C8() != 0 )
      sub_3894();
    v109 = sub_30934(30000000);
    v106 = sub_DAA8(v109);
  }
  if ( (unsigned __int8)sub_286C4(v106) != 0 && (unsigned __int8)sub_37B8() != 0 )
    sub_37B0();
  v11 = (*(__int64 (**)(void))(*((_QWORD *)a1 + 116) + 32LL))();
  v2 = v11;
  if ( v11 != 0 )
  {
    v11 = sub_286C4(v11);
    if ( (_BYTE)v11 != 0 )
    {
      v11 = sub_37A0();
      if ( (_BYTE)v11 != 0 )
LABEL_9:
        v11 = sub_37A8();
    }
  }
LABEL_261:
  if ( v9 == *v8 )
  {
    *v7 = v6;
    return v2;
  }
  else
  {
    v145 = sub_D774(v11);
    return sub_3518(v145);
  }
}
