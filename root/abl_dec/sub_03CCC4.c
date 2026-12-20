__int64 sub_3CCC4()
{
  unsigned __int64 v0; // x21
  __int64 v1; // x22
  _QWORD *v2; // x0
  __int64 v3; // x23
  _QWORD *v4; // x19
  __int64 v5; // x20
  __int64 v6; // x0
  __int64 v7; // x8
  __int64 v8; // x24
  __int64 v9; // x1
  __int64 v10; // x2
  __int64 v11; // x0
  const char *v12; // x0
  __int64 result; // x0
  __int64 v14; // x0
  __int64 v15; // x1
  __int64 v16; // x2
  __int64 v17; // x3
  unsigned __int64 v18; // x21
  __int64 v19; // x0
  char v20; // cf
  __int64 v21; // x0
  __int64 v22; // x0
  __int64 v23; // x0
  _QWORD *v24; // x0
  __int64 v25; // x26
  _QWORD *v26; // x19
  __int64 v27; // x20
  __int64 v28; // x0
  __int64 v29; // x8
  __int64 v30; // x27
  __int64 v31; // x1
  __int64 v32; // x2
  unsigned __int64 v33; // x0
  unsigned __int64 v34; // x25
  unsigned __int64 *v35; // x24
  char v36; // w28
  int v37; // w8
  __int64 *v38; // x25
  __int64 v39; // x8
  __int64 v40; // x0
  __int64 v41; // x8
  __int64 v42; // x0
  __int64 v43; // x25
  unsigned __int64 v44; // x28
  unsigned __int64 v45; // x24
  __int64 v46; // x0
  double v47; // x2
  __int64 v48; // x0
  __int64 v49; // x0
  __int64 v50; // x0
  __int64 v51; // x22
  __int64 *v52; // x23
  __int64 v53; // x8
  __int64 v54; // x0
  __int64 v55; // x8
  __int64 v56; // x0
  unsigned __int64 v57; // x21
  __int64 v58; // x0
  int v59; // w2
  unsigned __int64 v60; // x21
  __int64 v61; // x0
  __int64 v62; // x0
  __int64 v63; // x0
  __int64 v64; // x0
  __int64 v65; // x0
  __int64 v66; // x21
  __int64 v67; // x9
  __int64 v68; // x22
  __int64 v69; // x0
  __int64 v70; // x0
  __int64 v71; // x0
  __int64 v72; // x0
  __int64 v73; // x0
  __int64 v74; // x0
  __int64 v75; // x0
  __int64 v76; // x0
  __int64 v77; // x23
  __int64 v78; // x8
  __int64 v79; // x25
  __int64 v80; // x0
  __int64 v81; // x0
  __int64 v82; // x0
  __int64 v83; // x0
  __int64 (__fastcall *v84)(__int64, __int64, _QWORD); // x22
  __int64 v85; // x0
  __int64 v86; // x0
  __int64 v87; // x0
  unsigned __int64 i; // x28
  __int64 v89; // x0
  __int64 v90; // x0
  __int64 v91; // x9
  int v92; // w10
  int v93; // w11
  __int64 v94; // x0
  __int64 v95; // x0
  __int64 v96; // x0
  __int64 v97; // x0
  __int64 (__fastcall *v98)(__int64, __int64, _QWORD); // x21
  __int64 v99; // x0
  __int64 v100; // x0
  __int64 v101; // x0
  unsigned int j; // w21
  __int64 v103; // x0
  __int64 v104; // x0
  const char *v105; // x0
  __int64 v106; // x0
  __int64 v107; // x21
  __int64 v108; // x0
  __int64 v109; // x0
  __int64 v110; // x8
  __int64 v111; // x22
  __int64 v112; // x0
  __int64 v113; // x0
  __int64 v114; // x0
  __int64 v115; // x0
  __int64 v116; // x0
  __int64 v117; // x0
  __int64 v118; // x0
  __int64 v119; // x0

  v2 = (_QWORD *)sub_3E5DC();
  v3 = *v2;
  v4 = v2;
  v5 = *v2 - 72LL;
  v6 = ((__int64 (*)(void))sub_3E710)();
  v8 = *(_QWORD *)(v7 + 424);
  *(_QWORD *)(v3 - 8) = v8;
  sub_40ADC(v6, v9, v10);
  if ( v0 == 0 || (v11 = sub_2A748(v0, " ")) == 0 )
  {
    v12 = "Enter fastboot oem off-mode-charge 0/1";
    goto LABEL_7;
  }
  v1 = v11 + 1;
  if ( sub_2A47C(v11 + 1, "0") != 0 )
  {
    if ( sub_2A47C(v1, "1") != 0 )
    {
      v12 = "Invalid input entered";
LABEL_7:
      result = sub_38224(v12);
      goto LABEL_8;
    }
    v1 = 1;
  }
  else
  {
    v1 = 0;
  }
  sub_3E728(0);
  v14 = sub_3E71C();
  sub_295B4(v14, v15, v16, v17);
  if ( sub_228F8((unsigned int)v1) != 0 )
  {
    v18 = ((__int64 (*)(void))sub_3E858)();
    v19 = sub_3E84C();
    if ( v20 )
      v19 = sub_3E6F0(v19);
    if ( v18 >= 0xA )
      sub_3E810(v19);
    sub_3E820();
    v12 = (const char *)v5;
    goto LABEL_7;
  }
  v21 = sub_3E840();
  v22 = sub_3E830(v21);
  if ( v20 )
    v22 = sub_3E6F0(v22);
  if ( v0 >= 8 )
    sub_3E810(v22);
  sub_3E820();
  result = sub_382C4(v5);
LABEL_8:
  if ( v8 == *(_QWORD *)(v3 - 8) )
  {
    *v4 = v3;
    return result;
  }
  v23 = sub_D774(result);
  v24 = (_QWORD *)sub_3E890(v23);
  v25 = *v24;
  v26 = v24;
  v27 = *v24 - 584LL;
  v28 = ((__int64 (*)(void))sub_3E710)();
  v30 = *(_QWORD *)(v29 + 424);
  *(_QWORD *)(v25 - 8) = v30;
  sub_40ADC(v28, v31, v32);
  sub_3E888(v25 - 264);
  v33 = sub_3E888(v25 - 520);
  v34 = 0;
  v35 = (unsigned __int64 *)(v25 - 600);
  v36 = 0;
  *(_QWORD *)(v25 - 600) = 0;
  while ( 1 )
  {
    v33 = sub_3E6AC(v33);
    if ( v34 >= v33 )
      break;
    v37 = *(unsigned __int8 *)(v1 + v34);
    if ( v37 == 58 )
    {
      v36 = 1;
    }
    else
    {
      if ( v37 != 32 )
        break;
      ++v1;
      --v34;
    }
    ++v34;
  }
  if ( v36 != 0 )
  {
    v38 = (__int64 *)(v25 - 592);
    *v35 = 256;
    *(_QWORD *)(v25 - 592) = 0;
    if ( (sub_3E880(qword_56060, 0, v25 - 592) & 0x8000000000000000uLL) == 0
      && (v39 = *v38, *v38 != 0)
      && *(_QWORD *)v39 >= 0x20000u )
    {
      v42 = (*(__int64 (__fastcall **)(const __int16 *, __int64, __int64, _QWORD))(v39 + 48))(
              L"DisplayPanelOverride",
              v25 - 520,
              v25 - 600,
              0);
    }
    else
    {
      v40 = sub_3E864();
      v42 = (*(__int64 (__fastcall **)(__int64))(v41 + 72))(v40);
    }
    v43 = v42;
    if ( v42 == 0x800000000000000EuLL )
    {
      v43 = 0;
    }
    else if ( v42 < 0 )
    {
      v42 = sub_286C4(v42);
      if ( (_BYTE)v42 != 0 )
      {
        v42 = sub_3E6E8();
        if ( (_BYTE)v42 != 0 )
          v42 = sub_2824C(0x400000, "Display get variable failed with status(%d)!\n", v43);
      }
    }
    v44 = *v35;
    v33 = sub_3E6AC(v42);
    if ( v33 + v44 <= 0xFF && v43 == 0 )
    {
      v45 = *v35;
      if ( v45 != 0 )
      {
        if ( v45 >= 0x101 )
          sub_3E810(v33);
        v46 = sub_295B4(v25 - 264, 256, v25 - 520, v45);
        v33 = sub_286C4(v46);
        if ( (_BYTE)v33 != 0 )
        {
          v33 = sub_3E79C(v33);
          if ( (_BYTE)v33 != 0 )
            v33 = sub_3E5B4(64, "existing panel name (%a)\n", v47);
        }
      }
    }
  }
  v48 = sub_3E6AC(v33);
  v49 = sub_295B4(v25 - 264, 256, v1, v48);
  v50 = sub_3E728(v49);
  v51 = v50;
  if ( (unsigned __int64)(v50 + 1) >= 0x101 )
    sub_3E6F0(v50);
  v52 = (__int64 *)(v25 - 592);
  *(_QWORD *)(v25 - 592) = 0;
  if ( (sub_3E880(qword_56060, 0, v25 - 592) & 0x8000000000000000uLL) == 0
    && (v53 = *v52, *v52 != 0)
    && *(_QWORD *)v53 >= 0x20000u )
  {
    v56 = (*(__int64 (__fastcall **)(const __int16 *, __int64, __int64, _QWORD))(v53 + 40))(
            L"DisplayPanelOverride",
            v25 - 264,
            v51,
            0);
  }
  else
  {
    v54 = sub_3E864();
    v56 = (*(__int64 (__fastcall **)(__int64))(v55 + 88))(v54);
  }
  v57 = v56;
  if ( v56 == 0x800000000000000EuLL || (v56 & 0x8000000000000000uLL) == 0 )
  {
    v63 = sub_3E840();
    v64 = sub_3E830(v63);
    if ( v20 )
      v64 = sub_3E6F0(v64);
    if ( v57 >= 8 )
      sub_3E810(v64);
    sub_3E820();
    result = sub_382C4(v27);
  }
  else
  {
    v58 = sub_286C4(v56);
    if ( (_BYTE)v58 != 0 )
    {
      v58 = sub_3E6E8();
      if ( (_BYTE)v58 != 0 )
        v58 = sub_3E5B4(0x400000, "Display set variable failed with status(%d)!\n", v59);
    }
    v60 = sub_3E858(v58);
    v61 = sub_3E84C();
    if ( v20 )
      v61 = sub_3E6F0(v61);
    if ( v60 >= 0xA )
      sub_3E810(v61);
    v62 = sub_3E820();
    result = sub_3E7C0(v62);
  }
  if ( v30 == *(_QWORD *)(v25 - 8) )
  {
    *v26 = v25;
    return result;
  }
  v65 = sub_D774(result);
  v66 = *(_QWORD *)sub_1370(v65);
  *(_QWORD *)sub_3E804() = v66 - 80;
  v68 = *(_QWORD *)(v67 + 424);
  *(_QWORD *)(v66 - 8) = v68;
  sub_228C8();
  v69 = sub_3E7C8();
  v70 = sub_3E730(v69);
  sub_228A8(v70);
  v71 = sub_3E7C8();
  v72 = sub_3E730(v71);
  sub_228B8(v72);
  v73 = sub_3E7C8();
  v74 = sub_3E730(v73);
  sub_228D8(v74);
  v75 = sub_3E7C8();
  sub_3E730(v75);
  result = sub_382C4("");
  if ( v68 == *(_QWORD *)(v66 - 8) )
  {
    *v26 = v66;
    return result;
  }
  v76 = sub_D774(result);
  v77 = *(_QWORD *)sub_1370(v76);
  *(_QWORD *)sub_3E7F0() = v77 - 80;
  v79 = *(_QWORD *)(v78 + 424);
  *(_QWORD *)(v77 - 8) = v79;
  sub_40B90(v77 - 72);
  if ( MEMORY[0x62000000] != 1196182594 )
  {
    v105 = "magic not match.";
LABEL_90:
    result = sub_38224(v105);
    goto LABEL_91;
  }
  v80 = sub_41640(v77 - 72, 64, "UPLOAD_DATA_%08x_%a", 0x100000, COERCE_DOUBLE("bl_log.bin"));
  v81 = sub_3E708(v80);
  v82 = sub_3E7E0(v81);
  v83 = sub_37768(v82);
  v84 = *(__int64 (__fastcall **)(__int64, __int64, _QWORD))(*(_QWORD *)v83 + 16LL);
  v85 = sub_37768(v83);
  v86 = v84(129, 64, *(_QWORD *)(v85 + 16));
  v87 = sub_3AE64(v86);
  for ( i = 0; i >> 20 == 0; i += 0x8000LL )
  {
    v89 = sub_37768(v87);
    v90 = (*(__int64 (__fastcall **)(__int64, __int64, unsigned __int64))(*(_QWORD *)v89 + 16LL))(
            129,
            0x8000,
            i + 1644167168);
    v87 = sub_3AE64(v90);
  }
  v91 = 0;
  v92 = 1437226410;
  while ( (_DWORD)v91 != 12 )
  {
    v93 = *(_DWORD *)(v91 + 1644167240);
    v91 += 4;
    v92 += v93;
  }
  if ( MEMORY[0x62000054] != v92 )
  {
    v105 = "kernel addr not correct.";
    goto LABEL_90;
  }
  v94 = sub_41640(v77 - 72, 64, "UPLOAD_DATA_%08x_%a", MEMORY[0x62000050], COERCE_DOUBLE("kern_log.bin"));
  v95 = sub_3E708(v94);
  v96 = sub_3E7E0(v95);
  v97 = sub_37768(v96);
  v98 = *(__int64 (__fastcall **)(__int64, __int64, _QWORD))(*(_QWORD *)v97 + 16LL);
  v99 = sub_37768(v97);
  v100 = v98(129, 64, *(_QWORD *)(v99 + 16));
  v101 = sub_3AE64(v100);
  for ( j = 0; j < MEMORY[0x62000050]; j += 0x8000 )
  {
    v103 = sub_37768(v101);
    v104 = (*(__int64 (__fastcall **)(__int64, __int64, __int64))(*(_QWORD *)v103 + 16LL))(129, 0x8000, qword_6B408 + j);
    v101 = sub_3AE64(v104);
  }
  result = sub_3E788(v101);
LABEL_91:
  if ( v79 == *(_QWORD *)(v77 - 8) )
  {
    *v26 = v77;
  }
  else
  {
    v106 = sub_D774(result);
    v107 = *(_QWORD *)sub_1370(v106);
    v108 = sub_3E5D0();
    v109 = sub_3E710(v108, 0, 976);
    v111 = *(_QWORD *)(v110 + 424);
    *(_QWORD *)(v107 - 8) = v111;
    v112 = sub_40B90(v109);
    *(_BYTE *)(v107 - 984) = sub_3E7D4(v112);
    if ( sub_1E6C(v107 - 984) != 0 )
    {
      v113 = sub_3E7C8();
      result = sub_3E7C0(v113);
    }
    else
    {
      v114 = sub_1C9D8();
      v115 = sub_3E788(v114);
      sub_37774(v115);
      byte_6B406 = 1;
      result = sub_F7B8(v107 - 984);
    }
    if ( v111 == *(_QWORD *)(v107 - 8) )
    {
      *v26 = v107;
    }
    else
    {
      v116 = sub_D774(result);
      v117 = sub_286C4(v116);
      if ( (_BYTE)v117 != 0 )
      {
        v117 = sub_3E79C(v117);
        if ( (_BYTE)v117 != 0 )
          v117 = sub_3E794();
      }
      v118 = sub_3E7A4(v117);
      v119 = sub_3E77C(v118);
      return sub_38224(v119);
    }
  }
  return result;
}
