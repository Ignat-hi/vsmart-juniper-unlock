__int64 __fastcall sub_1D230(__int64 a1, char a2)
{
  _QWORD *v3; // x0
  __int64 v4; // x25
  _QWORD *v5; // x19
  char *v6; // x8
  __int64 v7; // x29
  unsigned int v8; // w27
  int v9; // w28
  __int64 v10; // x23
  unsigned __int64 v11; // x26
  char *v12; // x8
  char *v13; // x9
  __int64 v14; // x0
  __int64 v15; // x22
  __int64 v16; // x20
  _QWORD *v17; // x23
  int v18; // w8
  __int64 v19; // x0
  const char *v20; // x2
  __int64 v21; // x0
  __int64 v23; // x0
  char v25; // [xsp+Ch] [xbp-74h]
  __int64 v26; // [xsp+18h] [xbp-68h]

  v3 = (_QWORD *)sub_1370(a1);
  v4 = *v3;
  v5 = v3;
  *v3 -= 16LL;
  v26 = qword_571A8;
  *(_QWORD *)(v4 - 8) = qword_571A8;
  sub_1C648();
  dword_5C488 = dword_5C47C;
  *(_DWORD *)(v4 - 12) = 0;
  sub_428C4((__int64)qword_5C448, 0x40u);
  v25 = a2;
  v6 = (char *)&unk_57E58;
  if ( a2 != 0 )
    v6 = (char *)&unk_57368;
  v7 = 0;
  v8 = 0;
  qword_5C448[0] = (__int64)v6;
  v9 = 0;
  v10 = 0;
  if ( a2 != 0 )
    v11 = 10;
  else
    v11 = 9;
  while ( 1 )
  {
    v12 = &v6[v7];
    if ( v8 <= 1 && *((_DWORD *)v12 + 67) == 3 )
    {
      v13 = (char *)qword_5C448 + 4 * v8++;
      *((_DWORD *)v13 + 2) = v10;
    }
    *((_DWORD *)v12 + 68) = v9;
    v14 = sub_1BF38(qword_5C448[0] + v7, v4 - 12);
    v15 = v14;
    if ( v14 != 0 )
      break;
    if ( ++v10 >= v11 )
    {
      if ( a1 == 1 )
      {
        v17 = (_QWORD *)(v4 - 8);
        v16 = v26;
        if ( v25 != 0 )
          v18 = 7;
        else
          v18 = 9;
LABEL_27:
        dword_5C47C = v18;
      }
      else
      {
        v17 = (_QWORD *)(v4 - 8);
        v16 = v26;
        if ( a1 == 0 )
        {
          if ( v25 != 0 )
            v18 = 5;
          else
            v18 = 8;
          goto LABEL_27;
        }
      }
      dword_5C474 = 2;
      dword_5C478 = 2;
      v21 = sub_1CAA0(qword_5C448);
      v19 = sub_286C4(v21);
      if ( (_BYTE)v19 != 0 )
      {
        v19 = sub_286F0(0x400000);
        if ( (_BYTE)v19 != 0 )
          v19 = sub_2824C(0x400000, "Creating unlock keys detect event\n");
      }
      goto LABEL_31;
    }
    v7 += 280;
    v6 = (char *)qword_5C448[0];
    v9 += *(_DWORD *)(v4 - 12);
  }
  v19 = sub_286C4(v14);
  v17 = (_QWORD *)(v4 - 8);
  v16 = v26;
  if ( (_BYTE)v19 != 0 )
  {
    v19 = sub_286F0(0x80000000LL);
    if ( (_BYTE)v19 != 0 )
    {
      if ( v25 != 0 )
        v20 = "Unlock";
      else
        v20 = "Lock";
      v19 = sub_2824C(0x80000000LL, "Unable to show %a menu on screen: %r\n", v20, v15);
    }
  }
LABEL_31:
  if ( v16 == *v17 )
  {
    *v5 = v4;
    return v15;
  }
  else
  {
    v23 = sub_D774(v19);
    return sub_1D458(v23);
  }
}
