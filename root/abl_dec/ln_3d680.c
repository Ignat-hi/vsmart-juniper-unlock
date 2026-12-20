__int64 __fastcall sub_3D680(__int64 a1)
{
  _BYTE *v1; // x20
  _QWORD *v2; // x0
  __int64 v3; // x27
  _QWORD *v4; // x19
  __int64 v5; // x28
  __int64 v6; // x21
  char v7; // w22
  __int64 v8; // x0
  double v9; // x8
  double v10; // x9
  double v11; // x3
  __int64 v12; // x0
  __int64 v13; // x0
  __int64 v14; // x0
  __int64 v15; // x21
  __int64 v16; // x0
  __int64 v17; // x22
  __int64 *v18; // x21
  const char *v19; // x0
  __int64 *v20; // x22
  __int64 v21; // x0
  unsigned __int64 v22; // x26
  __int64 v23; // x0
  __int64 v24; // x1
  __int64 v25; // x2
  __int64 v26; // x0
  __int64 v27; // x0
  __int64 v28; // x0
  __int64 v29; // x1
  __int64 v30; // x0
  __int64 v31; // x0
  __int64 v32; // x0
  char v33; // cf
  __int64 v34; // x0
  __int64 result; // x0
  __int64 v36; // x0
  _QWORD *v37; // x0
  __int64 v38; // x25
  _QWORD *v39; // x19
  __int64 v40; // x20
  __int64 v41; // x0
  __int64 v42; // x8
  __int64 v43; // x26
  __int64 v44; // x1
  __int64 v45; // x2
  unsigned int v46; // w22
  __int64 v47; // x0
  unsigned __int64 v48; // x0
  __int64 v49; // x0
  const char *v50; // x0
  __int64 v51; // x0
  __int64 v52; // x0
  __int64 v53; // x0
  __int64 v54; // x0
  __int64 v55; // x0
  __int64 v56; // x0
  __int64 v57; // x0
  __int64 (__fastcall *v58)(__int64, __int64, _QWORD); // x20
  __int64 v59; // x0
  __int64 v60; // x0
  __int64 v61; // x0
  __int64 v62; // x0
  __int64 v63; // x1

  v2 = (_QWORD *)sub_3E774(a1);
  v3 = *v2;
  v4 = v2;
  *v2 -= 160LL;
  v5 = qword_571A8;
  *(_QWORD *)(v3 - 8) = qword_571A8;
  v6 = sub_2A748(v1, "partition-");
  *(_DWORD *)(v3 - 84) = 0;
  v7 = sub_18F10(v3 - 84);
  v8 = sub_3E754(&unk_72612);
  sub_3E760(v8);
  if ( v7 != 0 )
    v11 = v9;
  else
    v11 = v10;
  v12 = sub_41640(&unk_72652, 64, "%a", v11);
  sub_228D8(v12);
  v13 = sub_3E754(&unk_72692);
  sub_228D8(v13);
  sub_3E754(&unk_726D2);
  if ( sub_2A47C("all", v1) != 0 )
  {
    if ( v6 != 0 )
    {
      v14 = sub_3E744();
      if ( v14 != 0 )
      {
        v15 = v14;
        v16 = sub_2A398(":");
        v17 = v16;
        if ( (unsigned __int64)(v16 + 1) >= 3 )
          v16 = sub_3E6F0(v16);
        v18 = (__int64 *)(v15 + v17);
        if ( (unsigned __int64)sub_3E728(v16) >= 0x24 )
        {
          v19 = "Invalid partition name";
LABEL_29:
          result = sub_38224(v19);
          goto LABEL_30;
        }
        v28 = sub_3E5C4();
        sub_2AA5C(v28, v29);
        if ( (unsigned __int8)sub_1E188(v3 - 80) != 0 )
        {
          v30 = sub_1E0F8();
          *(_DWORD *)(v3 - 152) = v30;
          *(_WORD *)(v3 - 148) = WORD2(v30);
          v31 = sub_3E6B4(v3 - 152);
          sub_3E728(v31);
          v32 = sub_3E60C();
          if ( v33 )
            sub_3E6F0(v32);
          v34 = sub_3E71C();
          ((void (__fastcall *)(__int64))loc_2A6C8)(v34);
        }
      }
    }
    v18 = &qword_72470;
    while ( 1 )
    {
      v18 = (__int64 *)*v18;
      if ( v18 == nullptr )
        break;
      if ( sub_2A47C(v18[1], v1) == 0 )
      {
        v27 = v18[2];
        goto LABEL_27;
      }
    }
    v19 = "GetVar Variable Not found";
    goto LABEL_29;
  }
  v20 = &qword_72470;
  v18 = (__int64 *)":";
  while ( 1 )
  {
    v20 = (__int64 *)*v20;
    if ( v20 == nullptr )
      break;
    v21 = sub_291CC(v3 - 144, 64, v20[1], 64);
    v22 = sub_3E728(v21);
    if ( v22 + 1 >= 3 )
      sub_2AB8C("AsciiStrLen", 1412);
    if ( v22 >= 3 )
      sub_3E6BC("AsciiStrnCatS");
    v23 = sub_3E71C();
    sub_295B4(v23, v24, v25, v22);
    v26 = sub_295B4(v3 - 144, 64, v20[2], 64);
    sub_3E730(v26);
    sub_428C4(v3 - 144, 0x40u);
  }
  v27 = v3 - 144;
LABEL_27:
  result = sub_382C4(v27);
LABEL_30:
  if ( v5 == *(_QWORD *)(v3 - 8) )
  {
    *v4 = v3;
    return result;
  }
  v36 = sub_D774(result);
  v37 = (_QWORD *)sub_3E5DC(v36);
  v38 = *v37;
  v39 = v37;
  v40 = *v37 - 536LL;
  v41 = sub_3E710(v37, "DATA", 13);
  v43 = *(_QWORD *)(v42 + 424);
  *(_QWORD *)(v38 - 8) = v43;
  sub_40ADC(v41, v44, v45);
  v46 = sub_2A398("DATA");
  v47 = sub_3E688();
  if ( v33 )
    sub_3E6F0(v47);
  v48 = ((__int64 (__fastcall *)(__int64 *))loc_2A924)(v18);
  qword_72428 = v48;
  if ( v48 != 0 )
  {
    if ( v48 <= qword_72458 )
    {
      sub_41524(v38 - 520, 512, "D", v48);
      v53 = sub_2A398(v18);
      v54 = sub_291CC(v40 + v46, 13LL - v46, v18, v53);
      v55 = sub_3E708(v54);
      v56 = ((__int64 (__fastcall *)(_QWORD, __int64, __int64))v18)(*(_QWORD *)(v55 + 16), v40, 13);
      qword_72430 = 0;
      byte_72414 = 1;
      v57 = sub_37768(v56);
      v58 = *(__int64 (__fastcall **)(__int64, __int64, _QWORD))(*(_QWORD *)v57 + 16LL);
      v59 = sub_37768(v57);
      v60 = v58(129, 13, *(_QWORD *)(v59 + 16));
      result = sub_286C4(v60);
      if ( (_BYTE)result != 0 )
      {
        result = sub_3E6E8();
        if ( (_BYTE)result != 0 )
        {
          v61 = sub_37768(result);
          result = sub_3E700(v61, "CmdDownload: Send 12 %a\n", *(double *)(v61 + 16));
        }
      }
      goto LABEL_45;
    }
    v49 = sub_286C4(v48);
    if ( (_BYTE)v49 != 0 && (unsigned __int8)sub_3E56C(v49) != 0 )
      sub_2824C(0x80000000LL, "ERROR: Data size (%d) is more than max download size (%d)\n", qword_72428, qword_72458);
    v50 = "Requested download size is more than max allowed\n";
  }
  else
  {
    v51 = sub_286C4(0);
    if ( (_BYTE)v51 != 0 )
    {
      v52 = sub_3E56C(v51);
      if ( (_BYTE)v52 != 0 )
        sub_3E584(v52, "ERROR: Fail to get the number of bytes to download.\n");
    }
    v50 = "Failed to get the number of bytes to download";
  }
  result = sub_38224(v50);
LABEL_45:
  if ( v43 == *(_QWORD *)(v38 - 8) )
  {
    *v39 = v38;
  }
  else
  {
    v62 = sub_D774(result);
    return sub_3DB08(v62, v63);
  }
  return result;
}
