__int64 __fastcall sub_3ED50(__int64 a1)
{
  _QWORD *v1; // x0
  __int64 v2; // x24
  _QWORD *v3; // x19
  __int64 v4; // x20
  __int64 v5; // x25
  __int64 v6; // x0
  int v7; // w22
  int v8; // w23
  __int64 v9; // x0
  int v10; // w23
  __int64 v11; // x0
  int v12; // w23
  __int64 v13; // x0
  __int64 v14; // x3
  __int64 v15; // x8
  int v16; // w23
  __int64 v17; // x0
  __int64 v18; // x3
  __int64 v19; // x8
  int v20; // w23
  __int64 v21; // x0
  __int64 v22; // x2
  __int64 v23; // x3
  __int64 v24; // x8
  __int64 v25; // x23
  __int64 v26; // x0
  __int64 v27; // x3
  __int64 v28; // x8
  int v29; // w4
  __int64 v30; // x22
  int v31; // w0
  __int64 result; // x0
  __int64 v33; // x0
  _QWORD *v34; // x0
  __int64 v35; // x28
  _QWORD *v36; // x19
  __int64 v37; // x29
  __int64 v38; // x0
  _QWORD *v39; // x20
  _QWORD *v40; // x21
  __int64 v41; // x23
  __int64 v42; // x0
  __int64 v43; // x0
  __int64 v44; // x0
  __int64 v45; // x0
  __int64 v46; // x0
  __int64 v47; // x0
  __int64 v48; // x0
  __int64 v49; // x0
  char v50; // cf
  char v51; // zf
  __int64 v52; // x0
  __int64 v53; // x0
  __int64 v54; // x24
  __int16 v55; // x8^2
  unsigned int v56; // w9
  _BYTE *v57; // x23
  __int64 v58; // x0
  __int64 v59; // x25
  __int64 v60; // x0
  __int64 v61; // x0
  int v62; // w0
  __int64 v63; // x0
  unsigned __int64 v64; // x21
  __int64 v65; // x0
  __int64 v66; // x22
  __int64 v67; // x0
  __int64 v68; // x20
  __int64 v69; // x0
  _QWORD *v70; // x0
  __int64 v71; // x22
  _QWORD *v72; // x19
  __int64 v73; // x23
  int v74; // w20
  __int64 v75; // x0

  v1 = (_QWORD *)sub_1370(a1);
  v2 = *v1;
  v3 = v1;
  v4 = *v1 - 1032LL;
  *v1 -= 1040LL;
  v5 = qword_571A8;
  *(_QWORD *)(v2 - 8) = qword_571A8;
  v6 = sub_428C4(v4, 1024);
  v7 = sub_17DA8(v6);
  *(_DWORD *)(v2 - 1036) = 0;
  sub_3EB0C(v2 - 1036, 4);
  dword_73970 = v7;
  dword_7396C = *(_DWORD *)(v2 - 1036) + v7;
  v8 = sub_41640(v4, 1024, "%a:%d;", COERCE_DOUBLE("version"), (unsigned __int8)byte_73874);
  v9 = sub_40730();
  v10 = sub_40724(v9) + v8;
  v11 = sub_40730();
  v12 = sub_40724(v11) + v10;
  v13 = sub_40730();
  v16 = sub_41640(v13, v15 >> 32, "%a:%d;", COERCE_DOUBLE(v14 + 691), (unsigned int)&unk_73896) + v12;
  v17 = sub_40730();
  v20 = sub_41640(v17, v19 >> 32, "%a:%d;", COERCE_DOUBLE(v18 + 703), (unsigned int)&unk_738E8) + v16;
  v21 = sub_40730();
  v25 = sub_41640(v21, v24 >> 32, (const char *)(v22 + 709), v23 + 716) + v20;
  v26 = sub_40730();
  v30 = sub_41640(v26, v28 >> 32, "%a:%d;", COERCE_DOUBLE(v27 + 745), v29) + (int)v25;
  v31 = sub_40724(v4 + (int)v30);
  sub_40724(v4 + v31 + (int)v30);
  result = sub_3AD6C(v4);
  if ( v5 == *(_QWORD *)(v2 - 8) )
  {
    *v3 = v2;
  }
  else
  {
    v33 = sub_D774(result);
    v34 = (_QWORD *)sub_1370(v33);
    v35 = *v34;
    v36 = v34;
    *v34 -= 288LL;
    v37 = qword_571A8;
    *(_QWORD *)(v35 - 8) = qword_571A8;
    dword_73850 = 2;
    v38 = sub_3EB0C(&unk_73825, 32);
    v39 = (_QWORD *)(v35 - 272);
    v40 = (_QWORD *)(v35 - 280);
    v41 = sub_406D4(v38);
    if ( v41 == 0 )
    {
      v41 = sub_406BC();
      if ( v41 == 0 )
      {
        if ( *v39 == 32 )
        {
          v41 = sub_406A8();
          if ( v41 == 0 )
          {
            v41 = sub_40670();
            if ( v41 == 0 )
            {
              v42 = sub_40590(v35 - 264);
              sub_17DA8(v42);
              v43 = sub_40718();
              v44 = sub_40708(v43);
              if ( (unsigned __int64)(v44 + 1) >= 0x41 )
                sub_40558(v44);
              v41 = sub_406F8();
              if ( v41 == 0 )
              {
                v45 = sub_428C4(v35 - 264, 64);
                sub_309AC(v45);
                v46 = sub_40718();
                v47 = sub_40708(v46);
                if ( (unsigned __int64)(v47 + 1) >= 0x41 )
                  sub_40558(v47);
                v41 = sub_406F8();
                if ( v41 == 0 )
                {
                  v41 = (*(__int64 (**)(void))(*v40 + 32LL))();
                  if ( v41 == 0 )
                    sub_40668(&unk_73825, v35 - 200, *v39);
                }
              }
            }
          }
        }
        else
        {
          v41 = 80;
        }
      }
    }
    sub_40590(v35 - 136);
    v48 = sub_41640(v35 - 136, 128, "BuildSessionId Status=%d\n", v41);
    sub_40584(v48);
    v49 = sub_40578();
    if ( !v51 & v50 )
      sub_40558(v49);
    v52 = sub_405A8();
    if ( !v51 & v50 )
      sub_40548(v52);
    v53 = sub_295B4(&byte_72794, v41, v35 - 136, 128);
    dword_73848 = sub_17DA8(v53);
    dword_7384C = 3600000;
    v54 = sub_1D14(68);
    sub_84CC(v54, &unk_73804, 32);
    sub_84CC(v54 + 32, &unk_73825, 32);
    v55 = HIWORD(dword_73848);
    v56 = (unsigned int)dword_73848 >> 8;
    *(_BYTE *)(v54 + 64) = dword_73848;
    *(_BYTE *)(v54 + 65) = v56;
    *(_WORD *)(v54 + 66) = v55;
    v57 = (_BYTE *)sub_1D14(75);
    sub_84CC(v57, "vbl", 3);
    v57[3] = 68;
    v57[4] = 0;
    v57[5] = 0;
    v57[6] = 0;
    sub_84CC(v57 + 7, v54, 68);
    if ( v54 != 0 )
      sub_1D3C(v54);
    sub_428C4(&unk_73854, 32);
    v58 = sub_428C4(v35 - 264, 64);
    v59 = sub_406D4(v58);
    if ( v59 == 0 )
    {
      v59 = sub_406BC();
      if ( v59 == 0 )
      {
        if ( *v39 == 32 )
        {
          v59 = sub_406A8();
          if ( v59 == 0 )
          {
            v60 = sub_40694(&unk_73875);
            if ( (unsigned __int64)(v60 + 1) >= 0x100 )
              sub_40558(v60);
            v59 = sub_40684();
            if ( v59 == 0 )
            {
              v61 = sub_40694(&unk_738A7);
              if ( (unsigned __int64)(v61 + 1) >= 0xCE )
                sub_40558(v61);
              v59 = sub_40684();
              if ( v59 == 0 )
              {
                v62 = sub_41640(v35 - 264, 64, "%u", dword_7396C);
                v59 = (*(__int64 (__fastcall **)(_QWORD, __int64, _QWORD))(*v40 + 24LL))(*v40, v35 - 264, v62);
                if ( v59 == 0 )
                {
                  v59 = sub_40670();
                  if ( v59 == 0 )
                  {
                    v59 = (*(__int64 (**)(void))(*v40 + 24LL))();
                    if ( v59 == 0 )
                    {
                      v59 = (*(__int64 (**)(void))(*v40 + 32LL))();
                      if ( v59 == 0 )
                        sub_40668(&unk_73854, v35 - 200, *v39);
                    }
                  }
                }
              }
            }
          }
        }
        else
        {
          LODWORD(v59) = 80;
        }
      }
    }
    sub_40590(v35 - 136);
    v63 = sub_41640(v35 - 136, 128, "BuildSessionHash Status=%d\n", v59);
    v64 = sub_40584(v63);
    v65 = sub_40578();
    if ( !v51 & v50 )
      v65 = sub_40558(v65);
    if ( v64 > 0x1000 )
      sub_40548(v65);
    sub_295B4(&byte_72794, 4096 - v64, v35 - 136, 128);
    v66 = (int)sub_40AC4(v57, 75);
    v67 = sub_1D14(v66);
    *(_QWORD *)(v35 - 16) = 0;
    v68 = v67;
    sub_40978(v67, v66, v35 - 16, v57, 75);
    result = sub_3AD6C(v68);
    if ( v68 != 0 )
      result = sub_1D3C(v68);
    if ( v57 != nullptr )
      result = sub_1D3C(v57);
    if ( v37 == *(_QWORD *)(v35 - 8) )
    {
      *v36 = v35;
    }
    else
    {
      v69 = sub_D774(result);
      v70 = (_QWORD *)sub_1370(v69);
      v71 = *v70;
      v72 = v70;
      *v70 -= 32LL;
      v73 = qword_571A8;
      *(_QWORD *)(v71 - 8) = qword_571A8;
      v74 = sub_403E0();
      sub_428C4(v71 - 24, 16);
      sub_41640(v71 - 24, 16, "Status: %d", v74);
      result = sub_3AD6C(v71 - 24);
      if ( v73 == *(_QWORD *)(v71 - 8) )
      {
        *v72 = v71;
      }
      else
      {
        v75 = sub_D774(result);
        return sub_3F468(v75);
      }
    }
  }
  return result;
}
