__int64 __fastcall sub_3F5F0(__int64 a1, __int64 a2, unsigned int a3)
{
  unsigned __int64 v3; // x22
  __int64 v4; // x24
  unsigned __int64 v5; // x25
  unsigned __int64 *v8; // x0
  unsigned __int64 v9; // x29
  unsigned __int64 *v10; // x19
  _QWORD *v11; // x28
  __int64 v12; // x27
  __int64 v13; // x0
  unsigned int v14; // w21
  unsigned int v15; // w22
  __int64 v16; // x0
  __int64 v17; // x0
  __int64 v18; // x0
  __int64 v19; // x1
  const char *v20; // x2
  __int64 v21; // x0
  __int64 v22; // x0
  char v23; // cf
  char v24; // zf
  __int64 v25; // x8
  unsigned __int64 v26; // x23
  __int64 v27; // x0
  __int64 v28; // x0
  BOOL v29; // w8
  __int64 v30; // x0
  unsigned __int64 v31; // x23
  __int64 v32; // x0
  __int64 *v33; // x24
  __int64 v34; // x0
  _QWORD *v35; // x25
  __int64 v36; // x0
  _QWORD *v37; // x21
  __int64 v38; // x0
  __int64 v39; // x0
  __int64 v40; // x0
  __int64 v41; // x0
  __int64 v42; // x23
  __int64 v43; // x0
  __int64 v44; // x0
  unsigned int v45; // w20
  const char *v46; // x21
  double v47; // x0
  __int64 v48; // x0
  __int64 v49; // x0
  __int64 v50; // x0
  __int64 v51; // x1
  const char *v52; // x2
  __int64 v53; // x0
  unsigned __int64 v54; // x23
  __int64 v55; // x0
  __int64 v56; // x0
  __int64 result; // x0
  __int64 v58; // x0
  __int64 v59; // x0
  __int64 v60; // x1
  const char *v61; // x2
  __int64 v62; // x0
  __int64 v63; // x0
  __int64 v64; // x26
  __int64 v65; // x0
  __int64 v66; // x0
  __int64 v67; // x0
  __int64 v68; // x0
  __int64 v69; // x0
  __int64 v70; // x0
  __int64 v71; // x0
  __int64 v72; // x0
  unsigned int v73; // w2
  __int64 v74; // x22
  __int64 v75; // x1
  __int64 v76; // x23
  __int64 v77; // x24
  _QWORD *v78; // x0
  __int64 v79; // x28
  _QWORD *v80; // x19
  _DWORD *v81; // x21
  _DWORD *v82; // x11
  _DWORD *v83; // x12
  __int64 v84; // x29
  _QWORD *v85; // x20
  __int64 v86; // x0
  __int64 v87; // x0
  __int64 v88; // x0
  __int64 v89; // x1
  const char *v90; // x2
  __int64 v91; // x0
  unsigned __int64 v92; // x27
  __int64 v93; // x0
  __int64 v94; // x26
  char *v95; // x0
  __int64 v96; // x0
  __int64 v97; // x0
  unsigned __int64 v98; // x27
  __int64 v99; // x0
  __int64 v100; // x0
  __int64 v101; // x0
  __int64 v102; // x0
  __int64 v103; // x0
  unsigned __int64 v104; // x25
  __int64 v105; // x0
  __int64 v106; // x0
  __int64 v107; // x0
  __int64 v108; // x0
  __int64 v109; // x0
  __int64 v110; // x0
  __int64 v111; // x0
  __int64 v112; // x0
  __int64 v113; // x0
  unsigned __int64 v114; // x22
  __int64 v115; // x0
  __int64 v116; // x0
  unsigned __int64 v117; // x24
  __int64 v118; // x0
  __int64 v119; // x0
  __int64 v120; // x0
  __int64 v121; // x0
  __int64 v122; // x0
  __int64 v123; // x0
  __int64 v124; // x0
  __int64 v125; // x0
  __int64 v126; // x0
  __int64 v127; // x0
  __int64 v128; // x0
  __int64 v129; // x1
  __int64 v130; // [xsp+C8h] [xbp-78h]

  v8 = (unsigned __int64 *)sub_1370(a1);
  v9 = *v8;
  v10 = v8;
  v11 = (_QWORD *)(v9 - 8);
  *v8 -= 2400LL;
  v12 = qword_571A8;
  *(_QWORD *)(v9 - 8) = qword_571A8;
  v13 = sub_403E0();
  v14 = -2;
  if ( a2 == 0 || a3 < 0x101 )
    goto LABEL_67;
  v15 = v13;
  if ( (unsigned int)(v13 - 1) >= 2 )
  {
    v16 = sub_286C4(v13);
    if ( (_BYTE)v16 != 0 )
    {
      v16 = sub_40598();
      if ( (_BYTE)v16 != 0 )
        v16 = sub_2824C(0x80000000LL, "VsmVerifySession wrong state %d\n", v15);
    }
    v17 = sub_405C4(v16);
    v18 = sub_405EC(v17);
    v21 = sub_41640(v18, v19, v20, v15);
    v3 = sub_40584(v21);
    v22 = sub_40578();
    if ( !v24 & v23 )
      v22 = sub_40558(v22);
    if ( v3 > 0x1000 )
      sub_40548(v22);
    v13 = sub_405D4();
    v14 = -5;
    goto LABEL_67;
  }
  v25 = a3 - 256;
  v26 = v9 - 2392;
  v130 = v25;
  *(_QWORD *)(v9 - 2392) = 0;
  *(_QWORD *)(v9 - 2280) = 0;
  *(_QWORD *)(v9 - 2272) = 0;
  v3 = v9 - 2312;
  *(_QWORD *)(v9 - 2288) = 0;
  *(_QWORD *)(v9 - 2296) = 0;
  *(_QWORD *)(v9 - 2304) = 0;
  *(_QWORD *)(v9 - 2312) = 0;
  v4 = v9 - 2336;
  *(_QWORD *)(v9 - 2328) = 0;
  *(_QWORD *)(v9 - 2320) = 0;
  *(_QWORD *)(v9 - 2336) = 0;
  v5 = v9 - 2360;
  *(_QWORD *)(v9 - 2344) = 0;
  *(_QWORD *)(v9 - 2352) = 0;
  *(_QWORD *)(v9 - 2368) = 0;
  *(_QWORD *)(v9 - 2360) = 0;
  *(_QWORD *)(v9 - 2376) = 0;
  sub_40ADC(v9 - 1024, word_546E2, 1014);
  v27 = sub_40660(qword_55F70, 0, v9 - 2392);
  if ( v27 != 0 )
  {
    v13 = sub_286C4(v27);
    if ( (_BYTE)v13 != 0 )
    {
      v13 = sub_40598();
      v11 = (_QWORD *)(v9 - 8);
      if ( (_BYTE)v13 == 0 )
      {
LABEL_66:
        v14 = -3;
        goto LABEL_67;
      }
LABEL_19:
      v13 = sub_40624();
      goto LABEL_66;
    }
    v29 = false;
  }
  else
  {
    v28 = (*(__int64 (**)(void))(*(_QWORD *)v26 + 48LL))();
    if ( v28 != 0 )
    {
      v13 = sub_286C4(v28);
      v11 = (_QWORD *)(v9 - 8);
      if ( (_BYTE)v13 == 0 )
        goto LABEL_66;
      v13 = sub_40598();
      if ( (_BYTE)v13 == 0 )
        goto LABEL_66;
      goto LABEL_19;
    }
    v13 = (*(__int64 (**)(void))(*(_QWORD *)v26 + 24LL))();
    v3 = v13;
    if ( v13 == 0 )
    {
      v30 = (*(__int64 (**)(void))(*(_QWORD *)v26 + 16LL))();
      if ( v30 != 0 )
      {
        v3 = v30;
        if ( (unsigned __int8)sub_286C4(v30) != 0 && (unsigned __int8)sub_40598() != 0 )
          sub_40624();
        v31 = v9 - 1152;
        sub_40590(v9 - 1152);
        v32 = sub_41640(v9 - 1152, 128, "ASN1X509GetKeymaterial error %d\n\n", v3);
      }
      else
      {
        v33 = (__int64 *)(v9 - 2384);
        *(_QWORD *)(v9 - 2384) = 0;
        sub_42AB0(v9 - 2264, 72, 0);
        v34 = sub_1C98(524);
        v35 = (_QWORD *)(v9 - 2240);
        *(_QWORD *)(v9 - 2240) = v34;
        if ( v34 != 0 )
        {
          v36 = sub_1C98(524);
          v37 = (_QWORD *)(v9 - 2256);
          *(_QWORD *)(v9 - 2256) = v36;
          if ( v36 != 0 )
          {
            v38 = sub_40660(qword_55F80, 0, v9 - 2384);
            if ( v38 != 0 )
            {
              v3 = v38;
              if ( (unsigned __int8)sub_286C4(v38) != 0 && (unsigned __int8)sub_40598() != 0 )
                sub_2824C(0x80000000LL, "SecRSATestApp: LocateProtocol failed, Status = %x\n", v3);
            }
            else
            {
              v3 = (*(__int64 (**)(void))(*v33 + 8))();
              if ( v3 == 0 )
              {
                v3 = (*(__int64 (**)(void))(*v33 + 8))();
                if ( v3 == 0 )
                {
                  sub_40ADC(*v35, v9 - 1544, 520);
                  v64 = *v37;
                  sub_40ADC(*v37, v9 - 2064, 520);
                  *(_DWORD *)(v64 + 520) = 0;
                  v65 = *v33;
                  *(_DWORD *)(v9 - 2264) = 0;
                  v66 = (*(__int64 (__fastcall **)(__int64))(v65 + 16))(v65);
                  v3 = v66;
                  if ( v66 != 0 && (unsigned __int8)sub_286C4(v66) != 0 && (unsigned __int8)sub_40598() != 0 )
                    sub_2824C(0x80000000LL, "SecRSAVerifySig: Failed %d!\n", v3);
                }
              }
            }
          }
          else
          {
            v3 = 80;
          }
          if ( *v35 != 0 )
            sub_1D3C(*v35);
        }
        else
        {
          v3 = 80;
        }
        v39 = *(_QWORD *)(v9 - 2256);
        if ( v39 != 0 )
          sub_1D3C(v39);
        v31 = v9 - 2192;
        sub_40590(v9 - 2192);
        v32 = sub_41640(v9 - 2192, 128, "SecRSAVerify Status=%d\n", v3);
      }
      v5 = sub_40584(v32);
      v40 = sub_40578();
      if ( !v24 & v23 )
        v40 = sub_40558(v40);
      v4 = 4096 - v5;
      if ( v5 > 0x1000 )
        sub_40548(v40);
      v13 = sub_295B4(&byte_72794, 4096 - v5, v31, 128);
    }
    v29 = v3 == 0;
  }
  v11 = (_QWORD *)(v9 - 8);
  if ( !v29 )
    goto LABEL_66;
  v13 = sub_42970(a2, "vbl", 3);
  if ( (_DWORD)v13 != 0 || (_DWORD)(v13 = ((__int64 (__fastcall *)(__int64))loc_40524)(a2 + 3)) != 68 )
  {
    v14 = -2;
    goto LABEL_67;
  }
  v13 = sub_84BC(a2 + 7, &unk_73804, 32);
  if ( (_DWORD)v13 != 0 )
    goto LABEL_66;
  v13 = sub_84BC(a2 + 39, &unk_73825, 32);
  if ( (_DWORD)v13 != 0 )
    goto LABEL_66;
  v13 = ((__int64 (__fastcall *)(__int64))loc_40524)(a2 + 71);
  if ( (_DWORD)v13 != dword_73848 )
    goto LABEL_66;
  *(_QWORD *)(v9 - 16) = 0;
  v3 = 0x8000000000000009uLL;
  v5 = (unsigned int)sub_228A8(v13);
  v41 = sub_8A24(2064);
  if ( v41 != 0 )
  {
    v42 = v41;
    v43 = sub_B738();
    v4 = v43;
    if ( v43 != 0 )
    {
      v44 = sub_6F00(v43, &off_5C128, byte_54AD8, a2, v130, 1, 3, v9 - 16);
      if ( (_DWORD)v44 != 0 )
      {
        v45 = v44;
        if ( (unsigned __int8)sub_286C4(v44) != 0 && (unsigned __int8)sub_40598() != 0 )
        {
          if ( (_BYTE)v5 != 0 )
            v46 = "Unlocked";
          else
            v46 = "Locked";
          v47 = COERCE_DOUBLE(sub_6EAC(v45));
          sub_2824C(0x80000000LL, "ERROR: Device State %a, AvbSlotVerify returned %a\n", *(double *)&v46, v47);
        }
        v3 = 0x8000000000000001uLL;
      }
      else
      {
        v3 = 0;
      }
    }
    if ( *(_QWORD *)(v9 - 16) != 0 )
      sub_6DD0();
    if ( v4 != 0 )
      sub_B7E0(v4);
    v41 = sub_8688(v42);
  }
  v58 = sub_405C4(v41);
  v59 = sub_405EC(v58);
  v62 = sub_41640(v59, v60, v61, v3);
  v54 = sub_40584(v62);
  v63 = sub_40578();
  if ( !v24 & v23 )
    v63 = sub_40558(v63);
  if ( v54 > 0x1000 )
    sub_40548(v63);
  v13 = sub_405D4();
  if ( v3 == 0 )
  {
    v14 = 0;
    dword_73850 = 1;
    goto LABEL_75;
  }
  v14 = -6;
LABEL_67:
  v48 = sub_286C4(v13);
  if ( (_BYTE)v48 != 0 )
  {
    v48 = sub_40598();
    if ( (_BYTE)v48 != 0 )
      v48 = sub_2824C(0x80000000LL, "verify session failed, %d\n", v14);
  }
  v49 = sub_405C4(v48);
  v50 = sub_405EC(v49);
  v53 = sub_41640(v50, v51, v52, v14);
  v54 = sub_40584(v53);
  v55 = sub_40578();
  if ( !v24 & v23 )
    sub_40558(v55);
  v56 = sub_40568();
  if ( !v24 & v23 )
    sub_40548(v56);
  v13 = sub_405A0(&byte_72794, v3);
LABEL_75:
  if ( v12 == *v11 )
  {
    *v10 = v9;
    return v14;
  }
  v67 = sub_D774(v13);
  v68 = sub_40658(v67);
  v69 = sub_4062C(v68);
  if ( (_DWORD)v69 != 0 )
  {
    v70 = sub_286C4(v69);
    if ( (_BYTE)v70 != 0 )
    {
      v70 = sub_40598();
      if ( (_BYTE)v70 != 0 )
        v70 = sub_40624();
    }
    result = sub_40618(v70);
  }
  else
  {
    sub_40608();
    result = sub_40600(0, 0);
    if ( result == 0 )
    {
      if ( sub_40600(1, 0) == 0 )
      {
        v71 = sub_1E5C(0);
        sub_405F8(v71, 64, "\tDevice locked/critical_locked on AVB %d", v71);
        sub_382C4(v54 - 72);
      }
      result = sub_D990(2);
    }
  }
  if ( v4 == *(_QWORD *)v5 )
  {
    *v10 = v54;
    return result;
  }
  v72 = sub_D774(result);
  v74 = v73;
  v76 = v75;
  v77 = v72;
  v78 = (_QWORD *)sub_1370(v72);
  v79 = *v78;
  v80 = v78;
  v81 = (_DWORD *)(*v78 - 1312LL);
  v82 = (_DWORD *)(*v78 - 1300LL);
  v83 = (_DWORD *)(*v78 - 1304LL);
  *v78 = v81;
  v84 = qword_571A8;
  v85 = (_QWORD *)(v79 - 8);
  *(_QWORD *)(v79 - 8) = qword_571A8;
  *v82 = -1591535077;
  *v83 = -1637314660;
  *(_DWORD *)(v79 - 1308) = 1248343420;
  *v81 = -2102605537;
  if ( (unsigned __int64)sub_2A398(v77) >= 0x24 )
  {
    result = sub_38224("Invalid partition name");
    goto LABEL_130;
  }
  sub_2AA5C(v77, v79 - 1296);
  v86 = sub_4030C(v79 - 1296, 32);
  v87 = sub_405C4(v86);
  v88 = sub_405EC(v87);
  v91 = sub_41640(v88, v89, v90, v77);
  v92 = sub_40584(v91);
  v93 = sub_40578();
  if ( !v24 & v23 )
    v93 = sub_40558(v93);
  if ( v92 > 0x1000 )
    sub_40548(v93);
  sub_405A0(&byte_72794, 4096 - v92);
  v94 = sub_29B34("f");
  if ( (unsigned __int64)(2 * v94 + 2) >= 9 )
    sub_2AB8C("StrLen", 800);
  if ( sub_29CF4(v79 - 1296, "f", v94) != 0 )
  {
    v95 = "Invalid erase command";
  }
  else
  {
    v96 = sub_405C4(0);
    v97 = sub_405B8(v96);
    v98 = sub_40584(v97);
    v99 = sub_40578();
    if ( !v24 & v23 )
      v99 = sub_40558(v99);
    if ( v98 > 0x1000 )
      sub_40548(v99);
    v100 = sub_405A0(&byte_72794, 4096 - v98);
    v101 = sub_1E5C(v100);
    if ( (_DWORD)v101 != 3 && ((_DWORD)(v101 = sub_1E5C(v101)) == 3 || (_BYTE)(v101 = sub_12420()) == 0)
      || (_BYTE)(v101 = sub_228A8(v101)) != 0 )
    {
      v102 = sub_405C4(v101);
      v103 = sub_405B8(v102);
      v104 = sub_40584(v103);
      v105 = sub_40578();
      if ( !v24 & v23 )
        v105 = sub_40558(v105);
      if ( v104 > 0x1000 )
        sub_40548(v105);
      sub_405D4();
      result = ((__int64 (__fastcall *)(__int64, __int64, _QWORD))loc_38814)(v77, v76, (unsigned int)v74);
      goto LABEL_129;
    }
    v106 = sub_3F5F0(v101);
    if ( (_DWORD)v106 != 0 )
    {
      v95 = "Verify session failed";
    }
    else
    {
      v107 = sub_405C4(v106);
      v108 = sub_405B8(v107);
      sub_40584(v108);
      v109 = sub_40578();
      if ( !v24 & v23 )
        sub_40558(v109);
      v110 = sub_40568();
      if ( !v24 & v23 )
        sub_40548(v110);
      sub_405A0(&byte_72794, v74);
      v111 = ((__int64 (__fastcall *)(__int64))loc_3AF00)(v79 - 1296);
      if ( v111 != 0 )
      {
        v112 = sub_405C4(v111);
        v113 = sub_405B8(v112);
        v114 = sub_40584(v113);
        v115 = sub_40578();
        if ( !v24 & v23 )
          v115 = sub_40558(v115);
        if ( v114 > 0x1000 )
          sub_40548(v115);
        sub_405D4();
        v95 = "Erase frp failed";
      }
      else if ( ((__int64 (__fastcall *)(const char *))loc_3AF00)("c") != 0 )
      {
        v95 = "";
      }
      else
      {
        (*((void (__fastcall **)(__int64, __int64, _QWORD))off_6B330 + 45))(v79 - 1096, 1088, 0);
        v116 = sub_2A398("recovery\n--wipe_data\n--reason=MasterClearConfirm\n--locale=en_US\n");
        v117 = v116;
        if ( (unsigned __int64)(v116 + 1) >= 0x42 )
          sub_40558(v116);
        if ( v117 >= 0x42 )
          sub_2AB8C("AsciiStrnCpyS", 558);
        if ( sub_291CC(v79 - 1032, 1024, "recovery\n--wipe_data\n--reason=MasterClearConfirm\n--locale=en_US\n", v117) != 0 )
        {
          v95 = "Cannot WipeData";
        }
        else
        {
          v118 = sub_405C4(0);
          v119 = sub_405B8(v118);
          sub_40584(v119);
          v120 = sub_40578();
          if ( !v24 & v23 )
            sub_40558(v120);
          v121 = sub_405A8();
          if ( !v24 & v23 )
            sub_40548(v121);
          v122 = sub_405A0(&byte_72794, v79 - 1032);
          v123 = sub_E2E8(v122);
          if ( (_DWORD)v123 != 2 )
            goto LABEL_163;
          v124 = sub_405C4(v123);
          v125 = sub_405B8(v124);
          sub_40584(v125);
          v126 = sub_40578();
          if ( !v24 & v23 )
            sub_40558(v126);
          v127 = sub_405A8();
          if ( !v24 & v23 )
            sub_40548(v127);
          sub_405A0(&byte_72794, v79 - 1032);
          if ( sub_17FA8(v81) == 0 )
          {
LABEL_163:
            ((void (__fastcall *)(_DWORD *, __int64, __int64))loc_184A0)(v81, v79 - 1096, 1088);
            sub_382C4("Done!");
            result = sub_D990(1);
            goto LABEL_129;
          }
          v95 = "Cannot get Nand Misc partition";
        }
      }
    }
  }
  result = sub_38224(v95);
LABEL_129:
  v85 = (_QWORD *)(v79 - 8);
LABEL_130:
  if ( v84 == *v85 )
  {
    *v80 = v79;
  }
  else
  {
    v128 = sub_D774(result);
    return sub_4030C(v128, v129);
  }
  return result;
}
