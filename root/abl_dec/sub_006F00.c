__int64 __fastcall sub_6F00(_QWORD *a1, __int64 a2, __int64 a3, __int64 a4, int a5, char a6, int a7, _QWORD *a8)
{
  _QWORD *v14; // x0
  __int64 v15; // x24
  _QWORD *v16; // x19
  unsigned __int64 *v17; // x26
  __int64 v18; // x22
  __int64 v19; // x0
  __int64 v20; // x0
  __int64 v21; // x0
  __int64 v22; // x0
  __int64 v23; // x0
  __int64 v24; // x0
  __int64 v25; // x0
  __int64 v26; // x0
  __int64 v27; // x0
  __int64 v28; // x0
  __int64 v29; // x0
  __int64 v30; // x0
  __int64 v31; // x0
  __int64 v32; // x0
  __int64 v33; // x0
  __int64 v34; // x0
  __int64 v35; // x0
  __int64 v36; // x0
  _QWORD *v37; // x23
  int v38; // w20
  unsigned int v39; // w29
  __int64 v40; // x0
  __int64 v41; // x0
  __int64 v42; // x28
  __int64 v43; // x0
  __int64 v44; // x0
  __int64 v45; // x0
  __int64 v46; // x0
  __int64 v47; // x27
  __int64 v48; // x0
  __int64 v49; // x0
  char v50; // cf
  char v51; // zf
  __int64 v52; // x0
  __int64 v53; // x0
  __int64 v54; // x0
  __int64 v55; // x0
  __int64 v56; // x0
  __int64 v57; // x0
  __int64 v58; // x0
  __int64 v60; // x0
  __int64 v61; // x0
  unsigned __int8 v62; // w28
  __int64 v63; // x0
  unsigned __int8 v64; // w12
  unsigned __int16 v65; // w11
  unsigned int v66; // w28
  unsigned int v67; // w13
  unsigned __int64 v68; // x28
  unsigned __int64 v69; // x1
  _QWORD *v70; // x28
  _QWORD *v71; // x0
  _QWORD *v72; // x28
  __int64 v73; // x0
  unsigned int v74; // w21
  __int64 v75; // x29
  __int64 v76; // x0
  __int64 v77; // x0
  _QWORD *v78; // x0
  __int64 v79; // x0
  __int64 v80; // x0
  __int64 v81; // x0
  __int64 v82; // x0
  unsigned __int8 v83; // w10
  unsigned __int8 v84; // w14
  unsigned __int8 v85; // w13
  unsigned __int8 v86; // w28
  __int64 v87; // x0
  __int64 v88; // x0
  __int64 v89; // x0
  __int64 v90; // x0
  __int64 v91; // x0
  __int64 v92; // x0
  __int64 v93; // x0
  __int64 v94; // x0
  __int64 v95; // x0
  __int64 v96; // x0
  __int64 v97; // x0
  __int64 v98; // x0
  __int64 v99; // x0
  __int64 v100; // x8
  __int64 v101; // x28
  unsigned __int16 v102; // w0
  unsigned __int8 v103; // w17
  unsigned __int8 v104; // w10
  unsigned __int64 v105; // x11
  unsigned __int16 v106; // w14
  unsigned __int8 v107; // w15
  unsigned __int8 v108; // w8
  __int64 v109; // x27
  unsigned __int64 v110; // x28
  _QWORD *v111; // x1
  __int64 v112; // x0
  unsigned int v113; // w21
  __int64 v114; // x20
  _QWORD *v115; // x27
  __int64 v116; // x0
  __int64 v117; // x8
  __int64 v118; // x27
  __int64 v119; // x27
  unsigned __int16 v120; // w28
  __int64 v121; // x0
  unsigned __int8 *v122; // x10
  unsigned int v123; // t1
  unsigned __int8 v124; // w8
  unsigned __int8 v125; // w11
  unsigned __int64 v126; // x28
  __int64 v127; // x0
  __int64 v128; // x0
  unsigned __int64 v129; // x27
  __int64 v130; // x0
  __int64 v131; // x0
  __int64 v132; // x21
  __int64 v133; // x0
  __int64 v134; // x0
  __int64 v135; // x5
  __int64 v136; // x0
  __int64 v137; // x1
  __int64 v138; // x2
  __int64 v139; // x3
  int v140; // w28
  __int64 v141; // x21
  char v142; // w8
  __int64 v143; // x0
  __int64 v144; // x28
  __int64 v145; // x0
  __int64 v146; // x27
  __int64 v147; // x0
  __int64 v148; // x0
  __int64 v149; // x0
  __int64 v150; // x0
  __int64 v151; // x0
  __int64 v152; // x0
  __int64 v153; // x0
  __int64 v154; // x27
  __int64 v155; // x0
  __int64 v156; // x0
  unsigned __int64 v157; // x8
  __int64 v158; // x28
  __int64 v159; // x0
  __int64 v160; // x0
  __int64 v161; // x0
  __int64 v162; // x0
  __int64 v163; // x0
  __int64 v164; // x0
  __int64 v165; // x0
  __int64 v166; // x27
  __int64 v167; // x0
  __int64 v168; // x0
  __int64 v169; // x0
  __int64 *v170; // x8
  __int64 v171; // x0
  __int64 v172; // x0
  __int64 v173; // x0
  unsigned __int8 v174; // [xsp+34h] [xbp-14Ch]
  unsigned __int8 v175; // [xsp+38h] [xbp-148h]
  unsigned __int8 v176; // [xsp+3Ch] [xbp-144h]
  unsigned __int8 v177; // [xsp+40h] [xbp-140h]
  unsigned __int8 v178; // [xsp+48h] [xbp-138h]
  unsigned __int8 v179; // [xsp+50h] [xbp-130h]
  unsigned __int8 v180; // [xsp+58h] [xbp-128h]
  unsigned __int8 v181; // [xsp+60h] [xbp-120h]
  __int64 v182; // [xsp+70h] [xbp-110h]
  __int64 v183; // [xsp+78h] [xbp-108h]
  __int64 v184; // [xsp+80h] [xbp-100h]
  __int64 v185; // [xsp+80h] [xbp-100h]
  unsigned __int8 v186; // [xsp+88h] [xbp-F8h]
  unsigned __int8 v187; // [xsp+90h] [xbp-F0h]
  unsigned __int8 v188; // [xsp+98h] [xbp-E8h]
  __int64 v189; // [xsp+A0h] [xbp-E0h]
  unsigned __int8 *v190; // [xsp+B0h] [xbp-D0h]
  __int64 v191; // [xsp+B8h] [xbp-C8h]
  unsigned __int8 *v192; // [xsp+C0h] [xbp-C0h]
  __int64 v193; // [xsp+C0h] [xbp-C0h]
  __int64 v194; // [xsp+C0h] [xbp-C0h]
  unsigned __int8 v195; // [xsp+DCh] [xbp-A4h]
  unsigned int v196; // [xsp+DCh] [xbp-A4h]
  _QWORD *v197; // [xsp+E0h] [xbp-A0h]
  __int64 v198; // [xsp+E8h] [xbp-98h]
  unsigned __int8 v199; // [xsp+E8h] [xbp-98h]
  unsigned __int8 v200; // [xsp+F8h] [xbp-88h]
  unsigned __int64 v201; // [xsp+F8h] [xbp-88h]
  __int64 v202; // [xsp+100h] [xbp-80h]
  _QWORD *v205; // [xsp+118h] [xbp-68h]

  v14 = (_QWORD *)sub_1370(a1);
  v15 = *v14;
  v16 = v14;
  v17 = (unsigned __int64 *)(*v14 - 1168LL);
  *v14 = v17;
  v18 = qword_571A8;
  *(_QWORD *)(v15 - 8) = qword_571A8;
  if ( a1[8] == 0 )
  {
    v19 = ((__int64 (*)(void))sub_81DC)();
    v20 = sub_81D0(v19);
    v21 = sub_81C4(v20);
    v14 = (_QWORD *)sub_8504(v21);
  }
  if ( a1[3] == 0 )
  {
    v22 = sub_81DC(v14);
    v23 = sub_81D0(v22);
    v24 = sub_81C4(v23);
    v14 = (_QWORD *)sub_8504(v24);
  }
  if ( a1[10] == 0 )
  {
    v25 = sub_81DC(v14);
    v26 = sub_81D0(v25);
    v27 = sub_81C4(v26);
    v14 = (_QWORD *)sub_8504(v27);
  }
  if ( a1[5] == 0 )
  {
    v28 = sub_81DC(v14);
    v29 = sub_81D0(v28);
    v30 = sub_81C4(v29);
    v14 = (_QWORD *)sub_8504(v30);
  }
  if ( a1[6] == 0 )
  {
    v31 = sub_81DC(v14);
    v32 = sub_81D0(v31);
    v33 = sub_81C4(v32);
    v14 = (_QWORD *)sub_8504(v33);
  }
  if ( a1[9] == 0 )
  {
    v34 = sub_81DC(v14);
    v35 = sub_81D0(v34);
    v36 = sub_81C4(v35);
    v14 = (_QWORD *)sub_8504(v36);
  }
  v37 = (_QWORD *)(v15 - 8);
  v38 = a6 & 1;
  if ( a8 != nullptr )
    *a8 = 0;
  if ( a7 == 3 && v38 == 0 )
  {
    v39 = 8;
    goto LABEL_34;
  }
  v14 = (_QWORD *)sub_8A24(304);
  v205 = v14;
  if ( v14 == nullptr )
  {
    v39 = 1;
    goto LABEL_34;
  }
  v40 = sub_8A24(1024);
  v205[1] = v40;
  if ( v40 == 0 || (v41 = sub_8A24(768), v205[3] = v41, v41 == 0) )
  {
    v39 = 1;
LABEL_33:
    v14 = (_QWORD *)sub_6DD0(v205);
    goto LABEL_34;
  }
  v202 = a4;
  v42 = sub_8424();
  sub_84E0("vbmeta", "vbmeta");
  v43 = sub_8824("vbmeta", v42);
  if ( (_BYTE)v43 == 0 )
  {
    v54 = sub_81DC(v43);
    v55 = sub_81D0(v54);
    v56 = sub_82B0(v55);
    v14 = (_QWORD *)sub_81C4(v56);
    goto LABEL_31;
  }
  v44 = sub_8424();
  v45 = sub_88B4(v15 - 1128, 32, "vbmeta", v42, a3, v44);
  if ( (_BYTE)v45 == 0 )
  {
    v57 = sub_81DC(v45);
    v58 = sub_81D0(v57);
    v14 = (_QWORD *)sub_81C4(v58);
    v37 = (_QWORD *)(v15 - 8);
LABEL_31:
    v39 = 6;
    if ( v38 != 0 )
      goto LABEL_60;
LABEL_32:
    if ( v39 == 0 )
      goto LABEL_60;
    goto LABEL_33;
  }
  sub_84CC(v15 - 72, a4 + (unsigned int)(a5 - 64), 64);
  v46 = sub_C2C0(v15 - 72, v15 - 136);
  if ( (_BYTE)v46 != 0 )
  {
    v47 = *(unsigned __int8 *)(v15 - 108);
    v48 = ((__int64 (*)(void))sub_83DC)();
    v37 = (_QWORD *)(v15 - 8);
    v49 = sub_83FC(v48);
    if ( !(!v51 & v50) )
    {
      v62 = *(_BYTE *)(v15 - 116);
      v63 = sub_83DC(v49);
      v66 = v62 | (unsigned __int16)(v64 << 8) | (v65 << 16);
      sub_83C8(v63);
      v68 = v66 | ((unsigned __int64)v67 << 32);
      goto LABEL_38;
    }
    v52 = sub_81DC(v49);
    v53 = sub_838C(v52);
    sub_81D0(v53);
    sub_81E8(0x80000000LL);
  }
  else
  {
    v60 = sub_81DC(v46);
    v61 = sub_838C(v60);
    sub_81D0(v61);
    sub_81E8(0x400000);
    v37 = (_QWORD *)(v15 - 8);
  }
  v68 = 0;
  v47 = 0x10000;
LABEL_38:
  v14 = (_QWORD *)sub_89E0(v47);
  if ( v14 == nullptr )
  {
    v39 = 1;
    if ( v38 != 0 )
      goto LABEL_60;
    goto LABEL_32;
  }
  v69 = a4 + v68;
  v70 = v14;
  sub_84CC(v14, v69, v47);
  v197 = v70;
  v71 = v70;
  v72 = (_QWORD *)(v15 - 1152);
  v73 = sub_9524(v71, v47);
  v74 = v73;
  switch ( (int)v73 )
  {
    case 0:
      if ( *v72 == 0 || *(_QWORD *)(v15 - 1160) == 0 )
      {
        v79 = sub_81DC(v73);
        v80 = sub_81D0(v79);
        v81 = sub_81C4(v80);
        sub_8504(v81);
      }
      goto LABEL_47;
    case 1:
    case 4:
    case 5:
      v75 = sub_81DC(v73);
      v76 = sub_A3D4(v74);
      v77 = sub_838C(v76);
      sub_83B0(v77);
      sub_83A4(0x80000000LL, v75);
      v78 = v197;
      v39 = 3;
      v198 = 0;
      if ( v38 == 0 )
        goto LABEL_56;
      goto LABEL_48;
    case 2:
      v91 = sub_81DC(v73);
      v92 = sub_838C(v91);
      sub_81D0(v92);
      sub_81E8(0x80000000LL);
      v78 = v197;
      v39 = 6;
      goto LABEL_55;
    case 3:
      v93 = sub_81DC(v73);
      v94 = sub_838C(v93);
      sub_81D0(v94);
      sub_81E8(0x80000000LL);
      v78 = v197;
      v39 = 7;
      goto LABEL_55;
    default:
LABEL_47:
      v78 = v197;
      v39 = 0;
LABEL_48:
      v82 = sub_A168(v78, v15 - 656);
      v83 = *(_BYTE *)(v15 - 535);
      v195 = *(_BYTE *)(v15 - 536);
      v84 = *(_BYTE *)(v15 - 533);
      v85 = *(_BYTE *)(v15 - 534);
      if ( *v72 == 0 )
        goto LABEL_66;
      v199 = *(_BYTE *)(v15 - 533);
      v200 = *(_BYTE *)(v15 - 534);
      v86 = *(_BYTE *)(v15 - 535);
      *(_BYTE *)(v15 - 12) = 0;
      v87 = sub_7E4C(v82);
      if ( (_DWORD)v87 != 0 )
      {
        v88 = sub_8398();
        if ( !v51 )
        {
          v89 = sub_81DC(v88);
          v90 = sub_838C(v89);
          sub_81D0(v90);
          sub_81E8(0x80000000LL);
          v39 = 2;
        }
LABEL_52:
        v78 = v197;
LABEL_55:
        v198 = 0;
        goto LABEL_56;
      }
      if ( *(_BYTE *)(v15 - 12) == 0 )
      {
        v98 = sub_81DC(v87);
        v99 = sub_838C(v98);
        sub_81D0(v99);
        sub_81E8(0x80000000LL);
        v39 = 5;
        if ( v38 == 0 )
          goto LABEL_52;
      }
      v85 = v200;
      v83 = v86;
      v84 = v199;
LABEL_66:
      v100 = v205[2];
      v196 = (unsigned __int16)(v195 | (v83 << 8)) | ((unsigned __int16)(v85 | (v84 << 8)) << 16);
      v101 = v205[1] + 32 * v100;
      v205[2] = v100 + 1;
      *(_QWORD *)v101 = sub_8A5C("vbmeta");
      *(_QWORD *)(v101 + 8) = v197;
      __setReg(18, (void *)*(unsigned __int8 *)(v15 - 637));
      v102 = *(unsigned __int8 *)(v15 - 636) | (*(unsigned __int8 *)(v15 - 635) << 8);
      v103 = *(_BYTE *)(v15 - 632);
      v104 = *(_BYTE *)(v15 - 631);
      v105 = (unsigned __int16)(*(unsigned __int8 *)(v15 - 644) | (*(unsigned __int8 *)(v15 - 643) << 8))
           | ((unsigned __int16)(*(unsigned __int8 *)(v15 - 642) | (*(unsigned __int8 *)(v15 - 641) << 8)) << 16)
           | ((unsigned __int64)((unsigned __int16)(*(unsigned __int8 *)(v15 - 640)
                                                  | (*(unsigned __int8 *)(v15 - 639) << 8))
                               | ((unsigned __int16)(*(unsigned __int8 *)(v15 - 638) | ((unsigned __int8)KeGetPcr() << 8)) << 16)) << 32);
      v191 = v101;
      v106 = *(unsigned __int8 *)(v15 - 634) | (*(unsigned __int8 *)(v15 - 633) << 8);
      v107 = *(_BYTE *)(v15 - 629);
      v108 = *(_BYTE *)(v15 - 630);
      *(_DWORD *)(v101 + 24) = v74;
      *(_QWORD *)(v101 + 16) = v105
                             + (v102
                              | (v106 << 16)
                              | ((unsigned __int64)((unsigned __int16)(v103 | (v104 << 8))
                                                  | ((unsigned __int16)(v108 | (v107 << 8)) << 16)) << 32))
                             + 256;
      v198 = sub_C130(v197, v47, v17);
      v109 = v198;
      v110 = 0;
      v183 = v15 - 976;
      v111 = (_QWORD *)(v15 - 1144);
      break;
  }
  while ( 1 )
  {
    if ( v110 >= *v17 )
    {
      v205[6] = (unsigned __int16)(*(unsigned __int8 *)(v15 - 544) | (*(unsigned __int8 *)(v15 - 543) << 8))
              | ((unsigned __int16)(*(unsigned __int8 *)(v15 - 542) | (*(unsigned __int8 *)(v15 - 541) << 8)) << 16)
              | ((unsigned __int64)((unsigned __int16)(*(unsigned __int8 *)(v15 - 540)
                                                     | (*(unsigned __int8 *)(v15 - 539) << 8))
                                  | ((unsigned __int16)(*(unsigned __int8 *)(v15 - 538)
                                                      | (*(unsigned __int8 *)(v15 - 537) << 8)) << 16)) << 32);
      goto LABEL_127;
    }
    v112 = *(_QWORD *)(v109 + 8 * v110);
    v113 = v38;
    v114 = v109;
    v115 = v111;
    v116 = sub_BC80(v112);
    if ( (_BYTE)v116 == 0 )
    {
LABEL_123:
      v171 = sub_81DC(v116);
      sub_81D0(v171);
      sub_81E8(0x80000000LL);
      v140 = 6;
      v38 = v113;
      goto LABEL_126;
    }
    v117 = *v115;
    v201 = v110;
    if ( *v115 != 4 )
      break;
    v109 = v114;
    v116 = sub_B884(*(_QWORD *)(v114 + 8 * v110), v15 - 104);
    if ( (_BYTE)v116 == 0 )
      goto LABEL_123;
    v38 = v113;
    v134 = sub_833C();
    if ( (_DWORD)v135 == 0 )
    {
LABEL_125:
      v172 = sub_81DC(v134);
      sub_81D0(v172);
      sub_81E8(0x80000000LL);
      v140 = 6;
      goto LABEL_126;
    }
    v136 = sub_8318(a1, a2, a3, v113, v196, v135, *(_QWORD *)(v109 + 8 * v110) + 92LL, *(unsigned __int8 *)(v15 - 84));
    v140 = sub_5600(v136, v137, v138, v139);
    if ( (unsigned int)(v140 - 3) < 3 )
    {
      v39 = v140;
LABEL_97:
      v111 = (_QWORD *)(v15 - 1144);
      goto LABEL_106;
    }
    v111 = (_QWORD *)(v15 - 1144);
    if ( v140 != 0 )
      goto LABEL_126;
LABEL_106:
    v110 = v201 + 1;
  }
  v111 = v115;
  v109 = v114;
  if ( v117 != 3 )
  {
    v38 = v113;
    if ( v117 != 2 )
      goto LABEL_106;
    v118 = *(_QWORD *)(v109 + 8 * v110);
    if ( (unsigned __int8)sub_C584(v118, v15 - 1000) != 0 )
    {
      v192 = (unsigned __int8 *)(v15 - 944);
      v190 = (unsigned __int8 *)(v15 - 940);
      v119 = v118 + 132;
      v120 = *(unsigned __int8 *)(v15 - 944) | (*(unsigned __int8 *)(v15 - 943) << 8);
      v188 = *(_BYTE *)(v15 - 939);
      v121 = sub_8380(v119);
      v123 = *v122;
      v122 += 2;
      v189 = v123;
      v126 = v120 | ((unsigned __int64)(unsigned __int16)(v124 | (v125 << 8)) << 16);
      v186 = v122[1];
      v187 = *v122;
      v127 = sub_8824(v121, v126);
      if ( (_BYTE)v127 != 0 )
      {
        v128 = sub_8368(a2, v119, *v192);
        if ( v128 == 0 )
        {
          v140 = 0;
          goto LABEL_102;
        }
        v182 = v128;
        v184 = v119;
        v129 = *v192 | ((unsigned __int64)*(unsigned __int8 *)(v15 - 943) << 8);
        v130 = sub_835C(a3);
        v131 = sub_88B4(v15 - 1096, 32, v184, v129, a3, v130);
        if ( (_BYTE)v131 != 0 )
        {
          v178 = *(_BYTE *)(v15 - 983);
          v181 = *(_BYTE *)(v15 - 984);
          v177 = *(_BYTE *)(v15 - 981);
          v180 = *(_BYTE *)(v15 - 982);
          v179 = *(_BYTE *)(v15 - 980);
          v176 = *(_BYTE *)(v15 - 978);
          v174 = *(_BYTE *)(v15 - 977);
          v175 = *(_BYTE *)(v15 - 979);
          v132 = v184 + v126;
          v185 = v184 + v126;
          if ( (unsigned int)sub_84E0(v183, "sha256") != 0 )
          {
            v133 = sub_84E0(v183, "sha512");
            if ( (_DWORD)v133 != 0 )
              goto LABEL_115;
            sub_D224(v15 - 400);
            v155 = sub_8238(v15 - 400, v132, *v190);
            v156 = sub_820C(v155);
            sub_D250(v156);
            v133 = sub_D5BC(v15 - 400);
            v154 = 64;
          }
          else
          {
            sub_4318(v15 - 864);
            v152 = sub_8250(v15 - 864, v132, *v190);
            v153 = sub_820C(v152);
            sub_4400(v153);
            v133 = sub_449C(v15 - 864);
            v154 = 32;
          }
          v157 = (unsigned __int16)(*(unsigned __int8 *)(v15 - 936) | (*(unsigned __int8 *)(v15 - 935) << 8))
               | ((unsigned __int64)(unsigned __int16)(*(unsigned __int8 *)(v15 - 934)
                                                     | (*(unsigned __int8 *)(v15 - 933) << 8)) << 16);
          if ( (_DWORD)v157 != 0 )
          {
            v158 = v185
                 + (v189 & 0xFFFFFFFF000000FFuLL
                  | (unsigned __int16)(v188 << 8)
                  | ((unsigned __int64)(unsigned __int16)(v187 | (v186 << 8)) << 16));
          }
          else
          {
            v193 = v133;
            v158 = v15 - 1064;
            v159 = sub_876C(
                     "/home/vsmart/qb10_8815/workspace/JUNIPER_OPEN/android/bootable/bootloader/edk2/QcomModulePkg/Librar"
                     "y/avb/libavb/avb_slot_verify.c");
            v160 = sub_8200(v159, v159, 331776, 282624, 282624);
            sub_81E8(v160);
            v133 = v193;
            v157 = v154;
          }
          if ( v154 != v157 )
          {
LABEL_115:
            v164 = sub_81DC(v133);
            v165 = sub_81F0(v164);
            sub_81E8(v165);
            v140 = 6;
            v109 = v198;
            if ( v202 != 0 )
LABEL_116:
              sub_8688(v202);
LABEL_103:
            v111 = (_QWORD *)(v15 - 1144);
            if ( v140 != 0 )
            {
              if ( v38 == 0 )
                goto LABEL_126;
              v39 = v140;
              if ( (unsigned int)(v140 - 3) >= 3 )
                goto LABEL_126;
            }
            goto LABEL_106;
          }
          v161 = sub_86A4(v133, v158, v154);
          if ( (_DWORD)v161 != 0 )
          {
            v162 = sub_81DC(v161);
            v163 = sub_81F0(v162);
            v161 = sub_81E8(v163);
            v140 = 3;
          }
          else
          {
            v140 = 0;
          }
          v109 = v198;
          if ( v202 == 0 )
            goto LABEL_103;
          v166 = v205[4];
          if ( v166 == 32 )
          {
            v167 = sub_81DC(v161);
            v168 = sub_81F0(v167);
            sub_81E8(v168);
            v109 = v198;
            v140 = 1;
            goto LABEL_116;
          }
          v194 = v205[3];
          v205[4] = v166 + 1;
          v169 = sub_8A5C(v182);
          v170 = (__int64 *)(v194 + 24 * v166);
          *v170 = v169;
          v170[1] = v202;
          v170[2] = v181
                  | (unsigned __int16)(v178 << 8)
                  | ((unsigned __int16)(v180 | (v177 << 8)) << 16)
                  | ((unsigned __int64)((unsigned __int16)(v179 | (v175 << 8))
                                      | ((unsigned __int16)(v176 | (v174 << 8)) << 16)) << 32);
LABEL_102:
          v109 = v198;
          goto LABEL_103;
        }
        v151 = sub_81DC(v131);
        v149 = sub_81F0(v151);
      }
      else
      {
        v147 = sub_81DC(v127);
        v148 = sub_81F0(v147);
        v149 = sub_82B0(v148);
      }
      sub_8268(v149);
    }
    v140 = 6;
    goto LABEL_102;
  }
  v134 = sub_C920(*(_QWORD *)(v114 + 8 * v110), v15 - 32);
  v38 = v113;
  if ( (_BYTE)v134 == 0 )
    goto LABEL_125;
  v141 = *(_QWORD *)(v109 + 8 * v110) + 24LL;
  v134 = sub_82FC(v141, *(unsigned __int8 *)(v15 - 12));
  if ( (_BYTE)v134 == 0 )
    goto LABEL_125;
  sub_82E4();
  if ( (v196 & 1) != 0 )
  {
    if ( (v142 & 1) != 0 )
      goto LABEL_97;
  }
  else if ( (v142 & 2) != 0 )
  {
    goto LABEL_97;
  }
  v143 = v205[5];
  if ( v143 != 0 )
  {
    v144 = sub_8500(v143);
    v145 = sub_82BC();
    if ( v145 == 0 )
      goto LABEL_129;
    v146 = v145;
    sub_84CC(v145, v205[5], v144);
    *(_BYTE *)(v146 + v144) = 32;
    sub_8270(v146 + v144 + 1, v141, *(unsigned __int8 *)(v15 - 12));
    sub_8688(v205[5]);
    v205[5] = v146;
    v109 = v198;
    goto LABEL_97;
  }
  v150 = sub_828C();
  v205[5] = v150;
  if ( v150 != 0 )
  {
    sub_8270(v150, v141, *(unsigned __int8 *)(v15 - 12));
    goto LABEL_97;
  }
LABEL_129:
  v140 = 1;
LABEL_126:
  v39 = v140;
LABEL_127:
  v78 = v197;
  if ( v191 == 0 )
LABEL_56:
    sub_8688(v78);
  v14 = (_QWORD *)v198;
  if ( v198 != 0 )
    v14 = (_QWORD *)sub_8688(v198);
  if ( v38 == 0 )
    goto LABEL_32;
LABEL_60:
  if ( v38 == 0 && v39 != 0 )
  {
    v95 = sub_81DC(v14);
    v96 = sub_81D0(v95);
    v97 = sub_81C4(v96);
    v14 = (_QWORD *)sub_8504(v97);
  }
LABEL_34:
  if ( v18 == *v37 )
  {
    *v16 = v15;
    return v39;
  }
  else
  {
    v173 = sub_D774(v14);
    return sub_7E4C(v173);
  }
}
