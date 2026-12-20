__int64 sub_38D38()
{
  _QWORD *v0; // x19
  __int64 v1; // x21
  unsigned __int64 v2; // x27
  __int64 v3; // x29
  __int64 v4; // x9
  __int64 v5; // x25
  __int64 v6; // x0
  __int64 v7; // x22
  __int64 v8; // x0
  char v9; // cf
  char *v10; // x22
  __int64 v11; // x0
  unsigned __int64 v12; // x23
  unsigned __int64 v13; // x24
  __int64 v14; // x0
  __int64 v15; // x0
  __int64 v16; // x0
  unsigned int *v17; // x8
  unsigned int v18; // t1
  unsigned __int64 v19; // x10
  __int64 result; // x0
  unsigned __int64 v21; // x24
  unsigned __int64 v22; // x28
  __int64 v23; // x0
  unsigned __int64 v24; // x28
  __int64 v25; // x0
  const char *v26; // x2
  __int64 v27; // x0
  _QWORD *v28; // x0
  __int64 v29; // x24
  _QWORD *v30; // x19
  _QWORD *v31; // x26
  __int64 v32; // x25
  char v33; // w21
  __int64 v34; // x0
  _BYTE *v35; // x20
  const char *v36; // x0
  __int64 v37; // x0
  unsigned __int64 v38; // x22
  __int64 v39; // x0
  __int64 v40; // x0
  __int64 v41; // x0
  __int64 v42; // x0
  __int64 v43; // x0
  __int64 v44; // x0
  __int64 v45; // x0
  __int64 v46; // x0
  __int64 v47; // x0
  __int64 v48; // x0
  __int64 v49; // x0
  unsigned int v50; // w8
  __int64 v51; // x9
  int v52; // w21
  __int64 v53; // x27
  __int64 v54; // x0
  __int64 v55; // x20
  unsigned __int64 v56; // x21
  __int64 v57; // x0
  __int64 v58; // x20
  unsigned __int64 v59; // x21
  __int64 v60; // x0
  __int64 v61; // x0
  __int64 v62; // x0
  __int64 v63; // x1

  v3 = *(_QWORD *)sub_3E5DC();
  *(_QWORD *)sub_3E804() = v3 - 96;
  v5 = *(_QWORD *)(v4 + 424);
  *(_QWORD *)(v3 - 8) = v5;
  v6 = sub_2A020(v1, v3 - 84);
  v7 = sub_3E59C(v6);
  v8 = sub_3E58C();
  if ( v9 )
    sub_3E574(v8);
  v10 = (char *)(v7 + 1);
  v11 = sub_29B34("b");
  v12 = v11;
  v13 = 2 * v11;
  if ( (unsigned __int64)(2 * v11 + 2) >= 0xB )
    v11 = sub_3E574(v11);
  if ( (unsigned __int64)(2LL * (_QWORD)v10) >= 0x49 )
    v11 = sub_2AB8C("StrnCpyS", 329);
  if ( v13 >= 0xB )
    sub_3EAA8(v11);
  v14 = sub_3EAE8(v3 - 80, v10, "b");
  v15 = sub_3EACC(v14);
  sub_28D84(v3 - 80, 35, v1, v15);
  v16 = sub_1E9B8(v3 - 80);
  if ( (_DWORD)v16 == -1 )
  {
    result = sub_286C4(v16);
    if ( (_BYTE)result != 0 )
    {
      result = sub_3E56C(result);
      if ( (_BYTE)result != 0 )
        result = sub_3E5B4(0x80000000LL, "Error boot partition for slot: %s not found\n", v26);
    }
  }
  else
  {
    v17 = (unsigned int *)((char *)&unk_5C524 + 132 * (int)v16);
    v18 = v17[12];
    v17 += 12;
    v19 = (v18 | ((unsigned __int64)v17[1] << 32) & 0xFF3FFFFFFFFFFFFFuLL | 0x3B000000000000LL) >> 32;
    *v17 = v18;
    v17[1] = v19;
    result = sub_1EA40(1);
    v12 = 0;
    v21 = 0;
    v10 = &byte_72410;
    while ( v21 < (unsigned int)dword_7241C )
    {
      result = sub_2A748((_BYTE *)(v3 - 84), (_BYTE *)(qword_72438 + v12));
      if ( result != 0 )
      {
        v22 = sub_2A398("no");
        v23 = sub_3E60C();
        if ( v9 )
          v23 = sub_3E5FC(v23);
        if ( v22 >= 4 )
          sub_3E5EC(v23);
        sub_3EAF0();
        v2 = qword_72438 + v12 + 103;
        v24 = sub_2A398("no");
        v25 = sub_3E60C();
        if ( v9 )
          v25 = sub_3E5FC(v25);
        if ( v24 >= 4 )
          sub_3E5EC(v25);
        sub_3EAF0();
        result = sub_41640(qword_72438 + v12 + 107, 4, "%d", 7);
      }
      ++v21;
      v12 += 111LL;
    }
  }
  if ( v5 == *(_QWORD *)(v3 - 8) )
  {
    *v0 = v3;
    return result;
  }
  v27 = sub_D774(result);
  v28 = (_QWORD *)sub_3E774(v27);
  v29 = *v28;
  v30 = v28;
  v31 = (_QWORD *)(*v28 - 8LL);
  *v28 -= 112LL;
  v32 = qword_571A8;
  *(_QWORD *)(v29 - 24) = 0;
  *(_QWORD *)(v29 - 16) = 0;
  *(_QWORD *)(v29 - 40) = 0;
  *(_QWORD *)(v29 - 32) = 0;
  *(_QWORD *)(v29 - 56) = 0;
  *(_QWORD *)(v29 - 48) = 0;
  *(_QWORD *)(v29 - 72) = 0;
  *(_QWORD *)(v29 - 64) = 0;
  *(_QWORD *)(v29 - 8) = v32;
  *(_QWORD *)(v29 - 80) = 0x74006F006F0062LL;
  v33 = sub_1E188("b");
  *(_WORD *)(v29 - 100) = 0;
  *(_WORD *)(v29 - 102) = 0;
  *(_WORD *)(v29 - 104) = 0;
  if ( (unsigned __int8)sub_12420() != 0 && (unsigned __int8)sub_228A8() == 0 )
  {
    v36 = "Slot Change is not allowed in Lock State\n";
  }
  else if ( v33 != 0 )
  {
    if ( v3 == 84 )
    {
      v36 = "Invalid Input Parameters";
    }
    else
    {
      v34 = sub_3E744();
      if ( v34 != 0 )
      {
        v35 = (_BYTE *)(v34 + 1);
        if ( (unsigned __int64)sub_3E694() < 3 )
        {
          if ( sub_2A748(v35, "_") != 0 )
          {
            sub_2AA5C(v35, v29 - 88);
          }
          else
          {
            sub_3E9C0();
            v37 = sub_29B34(L"_");
            v12 = v37;
            v38 = 2 * v37;
            if ( (unsigned __int64)(2 * v37 + 2) >= 5 )
              v37 = sub_3E574(v37);
            if ( v38 >= 5 )
              sub_3EAA8(v37);
            v10 = (char *)(v29 - 88);
            v39 = sub_3EAE8(v29 - 88, 3, L"_");
            v40 = sub_3EACC(v39);
            v41 = sub_3EAD4(v40);
            if ( v9 )
              v41 = sub_3E574(v41);
            if ( v2 >= 7 )
              sub_3EA98(v41);
            sub_28D84(v29 - 88, 3, v29 - 96, v12);
          }
          if ( (sub_3E694() == 1 || (v42 = sub_3E694()) == 2)
            && ((v42 = sub_3E694(), v35[(unsigned int)v42] != 0) || (v42 = sub_2A748(byte_72488, v35)) == 0) )
          {
            v43 = sub_286C4(v42);
            if ( (_BYTE)v43 != 0 && (unsigned __int8)sub_3E56C(v43) != 0 )
              sub_3E968();
            v36 = "Invalid Slot Suffix";
          }
          else
          {
            v44 = sub_3EACC(v42);
            v45 = sub_3EAB8(v44);
            if ( v9 )
              v45 = sub_3E574(v45);
            if ( v12 >= 7 )
              sub_3EA98(v45);
            v46 = sub_28D84(v29 - 80, 35, v29 - 88, v10);
            v47 = sub_3EACC(v46);
            v48 = sub_3EAB8(v47);
            if ( v9 )
              v48 = sub_3E574(v48);
            if ( v12 >= 7 )
              sub_3EAA8(v48);
            sub_28B60(v29 - 104, 3, v29 - 88, v10);
            if ( sub_20790(v29 - 104, 1) == 0 )
            {
              v49 = sub_1E0F8();
              *(_DWORD *)(v29 - 112) = v49;
              *(_WORD *)(v29 - 108) = WORD2(v49);
              sub_3E6B4(v29 - 112);
              v50 = 0;
              do
              {
                v51 = v50 + 1LL;
                byte_72419[v50] = byte_72419[v51];
                v50 = 1;
              }
              while ( (unsigned int)v51 < 2 );
              v52 = 0;
              do
              {
                v53 = (unsigned __int16)v52;
                v54 = sub_2A748((_BYTE *)(qword_72438 + 111LL * (unsigned __int16)v52++), v35);
              }
              while ( v54 == 0 );
              v55 = qword_72438 + 111 * v53 + 99;
              v56 = sub_2A398("no");
              v57 = sub_3E60C();
              if ( v9 )
                v57 = sub_3E6F0(v57);
              if ( v56 >= 4 )
                sub_3EA88(v57);
              sub_291CC(v55, 4, "no", v56);
              v58 = qword_72438 + 111 * v53 + 103;
              v59 = sub_2A398("no");
              v60 = sub_3E60C();
              if ( v9 )
                v60 = sub_3E6F0(v60);
              if ( v59 >= 4 )
                sub_3EA88(v60);
              sub_291CC(v58, 4, "no", v59);
              sub_41640(qword_72438 + 111 * v53 + 107, 4, "%d", 7);
              v61 = sub_1EA40(3);
              result = sub_3E788(v61);
              goto LABEL_69;
            }
            v36 = "set_active failed";
          }
        }
        else
        {
          v36 = "Invalid Slot";
        }
      }
      else
      {
        v36 = "set_active _a or _b should be entered";
      }
    }
  }
  else
  {
    v36 = "This Command not supported";
  }
  result = sub_38224(v36);
LABEL_69:
  if ( v32 == *v31 )
  {
    *v30 = v29;
  }
  else
  {
    v62 = sub_D774(result);
    return sub_393D0(v62, v63);
  }
  return result;
}
