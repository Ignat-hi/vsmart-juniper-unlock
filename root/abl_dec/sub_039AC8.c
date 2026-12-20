__int64 __fastcall sub_39AC8(__int64 a1)
{
  _QWORD *v1; // x0
  __int64 v2; // x19
  _QWORD *v3; // x26
  __int64 v4; // x28
  __int64 v5; // x0
  _QWORD *v6; // x29
  __int64 v7; // x0
  unsigned __int64 v8; // x27
  __int64 v9; // x0
  unsigned __int64 v10; // x8
  __int64 v11; // x0
  const char *v12; // x1
  __int64 v13; // x0
  __int64 v14; // x0
  __int64 v15; // x0
  __int64 v16; // x21
  __int64 v17; // x0
  unsigned __int64 v18; // x8
  unsigned __int64 v19; // x9
  unsigned __int64 v20; // x10
  __int64 v21; // x12
  __int64 v22; // x0
  __int64 v23; // x0
  __int64 v24; // x8
  unsigned __int64 v25; // x9
  const char *v26; // x1
  unsigned __int64 v27; // x22
  __int64 v28; // x0
  __int64 v29; // x0
  unsigned __int64 v30; // x20
  __int64 v31; // x22
  __int64 v32; // x0
  char v33; // w29
  bool v34; // zf
  __int64 v35; // x8
  __int64 v36; // x0
  __int64 v37; // x22
  __int64 v38; // x0
  __int64 v39; // x0
  __int64 v40; // x0
  __int64 v41; // x0
  __int64 v42; // x0
  __int64 v43; // x8
  __int64 v44; // x9
  __int64 v45; // x1
  __int64 v46; // x0
  double v47; // x20
  __int64 v48; // x0
  __int64 v49; // x0
  __int64 v50; // x0
  double v51; // x22
  unsigned int v52; // w9
  char *v53; // x22
  char *v54; // x22
  int v55; // t1
  __int64 v56; // x10
  __int64 v57; // x8
  __int64 v58; // x9
  __int64 v59; // x27
  unsigned __int64 v60; // x25
  __int64 v61; // x0
  char v62; // cf
  __int64 v63; // x0
  __int64 v64; // x0
  __int64 v65; // x0
  __int64 v66; // x8
  __int64 v67; // x8
  __int64 v68; // x9
  __int64 v69; // x10
  unsigned __int64 v70; // x25
  __int64 v71; // x0
  __int64 v72; // x0
  __int64 v73; // x0
  __int64 v74; // x0
  char *v75; // x27
  unsigned __int64 v76; // x25
  __int64 v77; // x0
  __int64 v78; // x20
  __int64 v79; // x0
  __int64 v80; // x0
  __int64 v81; // x0
  __int64 v82; // x0
  __int64 v83; // x24
  __int64 v84; // x21
  __int64 v85; // x0
  __int64 v86; // x25
  __int64 v87; // x0
  __int64 v88; // x8
  __int64 v89; // x0
  const char *v90; // x2
  const char *v91; // x24
  int v92; // w21
  __int64 v93; // x0
  const char *v94; // x2
  __int64 v95; // x21
  __int64 v96; // x0
  const char *v97; // x2
  int v98; // w20
  __int64 v99; // x0
  __int64 v100; // x8
  __int64 v101; // x9
  __int64 v102; // x10
  __int64 v103; // x0
  const char *v104; // x2
  const char *v105; // x2
  const char *v106; // x2
  __int64 v107; // x0
  __int64 v108; // x0
  __int64 v109; // x0
  __int64 v110; // x0
  __int64 v111; // x0
  char v112; // w21
  char *v113; // x3
  __int64 v114; // x0
  unsigned __int8 v115; // w0
  __int64 v116; // x0
  unsigned __int8 v117; // w0
  __int64 v118; // x0
  char *v119; // x1
  __int64 v120; // x0
  __int64 v121; // x0
  __int64 i; // x20
  __int64 v123; // x0
  __int64 v124; // x21
  __int64 v125; // x0
  __int64 v126; // x22
  __int64 v127; // x0
  __int64 v128; // x20
  __int64 result; // x0
  __int64 v130; // x0
  __int64 v131; // [xsp+18h] [xbp-B8h]
  unsigned __int64 v132; // [xsp+28h] [xbp-A8h]
  unsigned int v133; // [xsp+4Ch] [xbp-84h]
  unsigned int v134; // [xsp+50h] [xbp-80h]
  int v135; // [xsp+54h] [xbp-7Ch]
  __int64 v136; // [xsp+58h] [xbp-78h]
  __int64 v137; // [xsp+60h] [xbp-70h]
  __int64 v138; // [xsp+68h] [xbp-68h]

  v1 = (_QWORD *)sub_1370(a1);
  v2 = *v1;
  v3 = v1;
  *v1 -= 224LL;
  v4 = qword_571A8;
  *(_QWORD *)(v2 - 8) = qword_571A8;
  qword_72440 = 0;
  qword_72448 = 0;
  qword_72450 = 0;
  v5 = sub_286C4(v1);
  if ( (_BYTE)v5 != 0 && (unsigned __int8)sub_3E79C(v5) != 0 )
    sub_3E794();
  v6 = (_QWORD *)(v2 - 8);
  if ( (*((__int64 (__fastcall **)(_QWORD, __int64, _QWORD, _QWORD))off_6B330 + 32))(0, 0x10000, 0, 0) < 0 )
  {
    v13 = sub_3E974();
    if ( (_BYTE)v13 != 0 && (unsigned __int8)sub_3E56C(v13) != 0 )
      sub_3E968();
  }
  v7 = (*((__int64 (__fastcall **)(__int64, __int64, void *, _QWORD, __int64))off_6B330 + 10))(
         512,
         8,
         &loc_3A954,
         0,
         v2 - 200);
  if ( v7 < 0 )
  {
    v8 = v7;
    v14 = sub_286C4(v7);
    if ( (_BYTE)v14 != 0 )
    {
      v14 = sub_3E56C(v14);
      if ( (_BYTE)v14 != 0 )
        v14 = sub_2824C(0x80000000LL, "Couldn't create Fastboot protocol send event: %r\n", v8);
    }
    goto LABEL_184;
  }
  v8 = 0x8000000000000009uLL;
  sub_3A990();
  *(_QWORD *)(v2 - 16) = 0;
  qword_72458 = 0;
  v9 = (*((__int64 (__fastcall **)(__int64, _QWORD, __int64, __int64, __int64))off_6B330 + 7))(
         v2 - 16,
         0,
         v2 - 24,
         v2 - 32,
         v2 - 36);
  if ( v9 == 0x8000000000000005uLL )
  {
    v10 = *(_QWORD *)(v2 - 16);
    if ( v10 < 0xFFFFFFFFFFFFF000uLL )
    {
      *(_QWORD *)(v2 - 16) = v10 + 4096;
      v15 = sub_1D14(v10 + 4096);
      if ( v15 != 0 )
      {
        v16 = v15;
        v17 = (*((__int64 (__fastcall **)(__int64, __int64, __int64, __int64, __int64))off_6B330 + 7))(
                v2 - 16,
                v15,
                v2 - 24,
                v2 - 32,
                v2 - 36);
        if ( v17 < 0 )
        {
          v22 = sub_286C4(v17);
          if ( (_BYTE)v22 != 0 )
          {
            v23 = sub_3E56C(v22);
            if ( (_BYTE)v23 != 0 )
              sub_3E584(v23, "ERROR: Failed to query memory map\n");
          }
        }
        else
        {
          v18 = 0;
          v19 = *(_QWORD *)(v2 - 32);
          v20 = 0;
          v21 = v16;
          while ( v18 < *(_QWORD *)(v2 - 16) / v19 )
          {
            if ( *(_DWORD *)v21 == 7 && v20 < *(_QWORD *)(v21 + 24) )
              v20 = *(_QWORD *)(v21 + 24);
            v21 += v19;
            ++v18;
          }
          qword_72458 = v20 << 12;
          if ( (unsigned __int8)sub_286C4(v17) != 0 && (unsigned __int8)sub_3E6E8() != 0 )
            sub_3E700();
        }
        v11 = sub_1D3C(v16);
      }
      else
      {
        v11 = sub_286C4(0);
        if ( (_BYTE)v11 != 0 )
        {
          v11 = sub_3E56C(v11);
          if ( (_BYTE)v11 != 0 )
          {
            v12 = "ERROR: Failed to allocate memory for memory map\n";
            goto LABEL_20;
          }
        }
      }
    }
    else
    {
      v11 = sub_286C4(0x8000000000000005uLL);
      if ( (_BYTE)v11 != 0 )
      {
        v11 = sub_3E56C(v11);
        if ( (_BYTE)v11 != 0 )
        {
          v12 = "ERROR: integer Overflow while adding additionalmemory to MemMapSize";
LABEL_20:
          v11 = sub_3E584(v11, v12);
        }
      }
    }
  }
  else
  {
    v11 = sub_286C4(v9);
    if ( (_BYTE)v11 != 0 )
    {
      v11 = sub_3E56C(v11);
      if ( (_BYTE)v11 != 0 )
      {
        v12 = "ERROR: Undefined response get memory map\n";
        goto LABEL_20;
      }
    }
  }
  v24 = qword_72458;
  if ( qword_72458 == 0 )
  {
    v14 = sub_286C4(v11);
    if ( (_BYTE)v14 == 0 )
      goto LABEL_184;
    v14 = sub_3E56C(v14);
    if ( (_BYTE)v14 == 0 )
      goto LABEL_184;
    v26 = "Failed to get free memory for fastboot buffer\n";
LABEL_52:
    v14 = sub_3E584(v14, v26);
    goto LABEL_184;
  }
  while ( 1 )
  {
    v25 = ((unsigned __int64)(3 * v24) >> 2) + 4095;
    qword_72458 = v25 & 0x7FFFFFFFFFFFF000LL;
    if ( v25 >> 26 == 0 )
    {
      v14 = sub_286C4(v11);
      if ( (_BYTE)v14 == 0 )
        goto LABEL_184;
      v14 = sub_3E56C(v14);
      if ( (_BYTE)v14 == 0 )
        goto LABEL_184;
      v26 = "ERROR: Allocation fail for minimim buffer for fastboot\n";
      goto LABEL_52;
    }
    if ( (v25 & 0x7FFFFFFFFFFFF000LL) >= 0x60000001 )
      qword_72458 = 1610612736;
    sub_37768();
    v11 = sub_3E9EC();
    if ( (v11 & 0x8000000000000000uLL) == 0 )
      break;
    v24 = qword_72458;
  }
  v27 = v11;
  if ( v11 != 0 )
  {
    v14 = sub_286C4(v11);
    if ( (_BYTE)v14 != 0 )
    {
      v14 = sub_3E56C(v14);
      if ( (_BYTE)v14 != 0 )
        v14 = sub_3E584(v14, "Not enough memory to Allocate Fastboot Buffer\n");
    }
    v8 = v27;
    goto LABEL_184;
  }
  v28 = (*((__int64 (__fastcall **)(_QWORD, __int64, _QWORD))off_6B330 + 45))(*(_QWORD *)(v2 - 208), qword_72458, 0);
  v29 = sub_286C4(v28);
  if ( (_BYTE)v29 != 0 )
  {
    v29 = sub_3E6E8();
    if ( (_BYTE)v29 != 0 )
      v29 = sub_3E700();
  }
  v30 = (unsigned __int64)qword_72458 >> ((unsigned int)sub_E2E8(v29) != 2);
  qword_72458 = v30;
  v31 = *(_QWORD *)(v2 - 208);
  sub_40B90(v2 - 72);
  sub_3E888(v2 - 136);
  *(_DWORD *)(v2 - 216) = 0;
  *(_DWORD *)(v2 - 212) = 0;
  v32 = sub_1E188("b");
  v33 = v32;
  qword_72428 = v30;
  qword_72480 = v30;
  qword_72440 = v31;
  qword_72448 = v31;
  v34 = (unsigned int)sub_E2E8(v32) == 2;
  v35 = v31 + qword_72458;
  if ( v34 )
    v35 = v31;
  qword_72450 = v35;
  *(_DWORD *)(v2 - 220) = 0;
  *(_QWORD *)(v2 - 192) = 0;
  v36 = sub_F390(&unk_72492, 64);
  if ( v36 != 0 )
  {
    v37 = v36;
    v14 = sub_286C4(v36);
    v6 = (_QWORD *)(v2 - 8);
    if ( (_BYTE)v14 != 0 )
    {
      v14 = sub_3E56C(v14);
      if ( (_BYTE)v14 != 0 )
        v14 = sub_2824C(0x80000000LL, "Error Finding board serial num: %x\n", v37);
    }
    goto LABEL_183;
  }
  v38 = sub_3DB08("kernel", "uefi");
  sub_3EA58(v38);
  v39 = sub_3EA04("max-download-size");
  v40 = sub_118F8(v39);
  if ( (_BYTE)v40 != 0 )
    v40 = sub_3DB08("is-userspace", "no");
  sub_3EA58(v40);
  sub_3EA04("product");
  v41 = sub_3DB08("serialno", &unk_72492);
  v42 = sub_18630(v41);
  if ( (unsigned __int8)sub_3E760(v42) != 0 )
    v45 = v43;
  else
    v45 = v44;
  v46 = sub_3DB08("secure", v45);
  *(_QWORD *)&v47 = v2 - 72;
  if ( v33 != 0 )
  {
    v48 = sub_1F968(v46);
    v49 = sub_3DB7C(v48);
    if ( (unsigned __int8)sub_286C4(v49) != 0 && (unsigned __int8)sub_3E6E8() != 0 )
      sub_3E904();
  }
  sub_1E708(v2 - 216);
  v133 = *(_DWORD *)(v2 - 216);
  v50 = (*((__int64 (__fastcall **)(void *, __int64, _QWORD))off_6B330 + 45))(&unk_6B410, 28672, 0);
  *(_QWORD *)&v51 = v2 - 136;
  v6 = (_QWORD *)(v2 - 8);
  v52 = 1;
  v131 = v4;
  v132 = 0;
  while ( 2 )
  {
    if ( v52 <= v133 )
    {
      v53 = (char *)&unk_5C524 + 132 * v52;
      v55 = *((unsigned __int16 *)v53 + 28);
      v54 = v53 + 56;
      if ( v55 == 0 )
        goto LABEL_149;
      v134 = v52;
      sub_3EA18(v50);
      v138 = v56;
      v59 = v57 + v56 * v58;
      sub_2A020(v54, v59);
      v137 = v59 + 32;
      v60 = sub_2A398("partition-size:");
      v61 = sub_3E91C();
      if ( v62 )
        v61 = sub_3E5FC(v61);
      if ( v60 >= 0x11 )
        sub_3E5EC(v61);
      v63 = sub_3EA44();
      v64 = sub_3E618(v63);
      v65 = sub_3EA30(v64);
      if ( v65 < 0 )
      {
        v135 = 0;
      }
      else
      {
        *(_QWORD *)(v2 - 144) = 0;
        v65 = sub_3E9F8(v54, v2 - 144);
        if ( v65 != 0 )
          goto LABEL_85;
        v66 = *(_QWORD *)(v2 - 144);
        if ( v66 != 0 )
        {
          v65 = sub_41640(
                  (char *)&unk_6B410 + 224 * v138 + 96,
                  64,
                  " 0x%llx",
                  (*(_QWORD *)(*(_QWORD *)(v66 + 8) + 24LL) + 1LL) * *(unsigned int *)(*(_QWORD *)(v66 + 8) + 12LL));
          v135 = 1;
        }
        else
        {
          v65 = sub_286C4(0);
          if ( (_BYTE)v65 != 0 )
          {
            v65 = sub_3E56C(v65);
            if ( (_BYTE)v65 != 0 )
              v65 = sub_3E928(0x80000000LL, "BlockIo for %s is corrupted\n", v106);
          }
LABEL_85:
          v135 = 0;
        }
      }
      sub_3EA18(v65);
      v136 = v67 + v69 * v68 + 64;
      v70 = sub_2A398("partition-type:");
      v71 = sub_3E91C();
      if ( v62 )
        v71 = sub_3E5FC(v71);
      if ( v70 >= 0x11 )
        sub_3E5EC(v71);
      v72 = sub_3EA44();
      v73 = sub_3E618(v72);
      v74 = sub_3EA30(v73);
      if ( (v74 & 0x8000000000000000uLL) == 0 )
      {
        v75 = (char *)&unk_6B410 + 224 * v138 + 160;
        v76 = sub_2A398("raw");
        v77 = sub_3E654();
        if ( v62 )
          v77 = sub_3E5FC(v77);
        if ( v76 >= 5 )
          sub_3E5EC(v77);
        sub_291CC(v75, 32, "raw", v76);
        v74 = sub_2A020(v54, v2 - 168);
        v78 = 0;
        while ( 2 )
        {
          if ( v78 == 672 )
          {
            v4 = v131;
            v98 = 1;
            v6 = (_QWORD *)(v2 - 8);
            goto LABEL_136;
          }
          v79 = sub_2A398(&aSystem_0[v78]);
          v74 = sub_2A56C(v2 - 168, &aSystem_0[v78], v79);
          if ( v74 != 0 )
            goto LABEL_106;
          *(_QWORD *)(v2 - 176) = 0;
          v80 = sub_3E9F8(v54, v2 - 176);
          if ( v80 != 0 )
          {
            v81 = sub_286C4(v80);
            if ( (_BYTE)v81 != 0 )
            {
              v81 = sub_3E56C(v81);
              if ( (_BYTE)v81 != 0 )
                v81 = sub_3E928(0x80000000LL, "Failed to Info for %s partition\n");
            }
            break;
          }
          v83 = *(_QWORD *)(v2 - 176);
          if ( v83 != 0 )
          {
            v84 = *(unsigned int *)(*(_QWORD *)(v83 + 8) + 12LL);
            v85 = sub_1D14(v84);
            if ( v85 != 0 )
            {
              v86 = v85;
              v87 = (*(__int64 (__fastcall **)(__int64, _QWORD, _QWORD, __int64, __int64))(v83 + 24))(
                      v83,
                      **(unsigned int **)(v83 + 8),
                      0x400 / (unsigned int)v84,
                      v84,
                      v85);
              v88 = v86 + 1024;
              if ( (unsigned int)v84 <= 0x400 )
                v88 = v86;
              if ( *(unsigned __int16 *)(v88 + 56) == 61267 )
              {
                v89 = sub_286C4(v87);
                if ( (_BYTE)v89 != 0 )
                {
                  v89 = sub_3E6E8();
                  if ( (_BYTE)v89 != 0 )
                    v89 = sub_3E928(0x400000, "%s Found EXT FS type\n", v90);
                }
                sub_3EA28(v89);
                v91 = "ext4";
                goto LABEL_127;
              }
              v92 = *(_DWORD *)v88;
              v93 = sub_286C4(v87);
              if ( v92 == -218816496 )
              {
                if ( (_BYTE)v93 != 0 )
                {
                  v93 = sub_3E6E8();
                  if ( (_BYTE)v93 != 0 )
                    v93 = sub_3E928(0x400000, "%s Found F2FS FS type\n", v94);
                }
                sub_3EA28(v93);
                v91 = "f2fs";
LABEL_127:
                v95 = sub_2A398(v91);
                v96 = sub_3E688();
                if ( v62 )
                  sub_3E5FC(v96);
                v74 = sub_2A278(v75, v91, v95);
LABEL_106:
                v78 += 224;
                continue;
              }
              if ( (_BYTE)v93 != 0 )
              {
                v93 = sub_3E6E8();
                if ( (_BYTE)v93 != 0 )
                  v93 = sub_3E928(0x400000, "%s No Known FS type Found\n", v97);
              }
              v81 = sub_3EA28(v93);
            }
            else
            {
              v81 = sub_286C4(0);
              if ( (_BYTE)v81 != 0 )
              {
                v81 = sub_3E56C(v81);
                if ( (_BYTE)v81 != 0 )
                  v81 = sub_3E928(0x80000000LL, "Failed to allocate buffer for superblock %s\n");
              }
            }
          }
          else
          {
            v81 = sub_286C4(0);
            if ( (_BYTE)v81 != 0 )
            {
              v81 = sub_3E56C(v81);
              if ( (_BYTE)v81 != 0 )
                v81 = sub_3E928(0x80000000LL, "BlockIo for %s is corrupted\n");
            }
          }
          break;
        }
        v82 = sub_3E728(v81);
        v74 = sub_291CC(v75, 32, &aSystem_0[v78 + 160], v82);
        goto LABEL_106;
      }
      v98 = 0;
LABEL_136:
      if ( v135 != 0 )
      {
        v99 = sub_3EA18(v137);
        v103 = sub_3DB08(v99, v100 + v102 * v101 + 96);
        if ( v98 != 0 )
          goto LABEL_138;
LABEL_144:
        v50 = sub_286C4(v103);
        if ( (_BYTE)v50 != 0 )
        {
          v50 = sub_3E56C(v50);
          *(_QWORD *)&v47 = v2 - 72;
          if ( (_BYTE)v50 != 0 )
            v50 = sub_3E928(0x80000000LL, "Error Publishing type info for %s partition\n", v105);
          v132 = 0x8000000000000002uLL;
LABEL_148:
          v52 = v134;
LABEL_149:
          *(_QWORD *)&v51 = v2 - 136;
          ++v52;
          continue;
        }
        v132 = 0x8000000000000002uLL;
      }
      else
      {
        v103 = sub_286C4(v74);
        if ( (_BYTE)v103 != 0 )
        {
          v103 = sub_3E56C(v103);
          if ( (_BYTE)v103 != 0 )
            v103 = sub_3E928(0x80000000LL, "Error Publishing size info for %s partition\n", v104);
        }
        v132 = 0x8000000000000002uLL;
        if ( v98 == 0 )
          goto LABEL_144;
LABEL_138:
        v50 = sub_3DB08(v136, (char *)&unk_6B410 + 224 * v138 + 160);
      }
      *(_QWORD *)&v47 = v2 - 72;
      goto LABEL_148;
    }
    break;
  }
  if ( v132 != 0 )
  {
    v107 = sub_286C4(v50);
    if ( (_BYTE)v107 != 0 )
    {
      v108 = sub_3E56C(v107);
      if ( (_BYTE)v108 != 0 )
        sub_3E584(v108, "Failed to publish part info for all partitions\n");
    }
  }
  sub_F5C8(*(_QWORD *)&v47, 64);
  sub_E618(*(_QWORD *)&v51, 64);
  sub_41640(&unk_72552, 64, "%a %a", v47, v51);
  sub_3E5E4("variant");
  v109 = sub_E658(v2 - 220);
  sub_3EA0C(v109);
  v110 = sub_3E5E4("logical-block-size");
  v111 = sub_E2E8(v110);
  if ( (_DWORD)v111 == 2 )
    *(_DWORD *)(v2 - 220) <<= 6;
  sub_3EA0C(v111);
  sub_3E5E4("erase-block-size");
  sub_228E8(v2 - 192);
  sub_3DB08("version-bootloader", *(_QWORD *)(v2 - 192) + 16LL);
  sub_3DB08("version-baseband", *(_QWORD *)(v2 - 192) + 80LL);
  v112 = sub_18F10(v2 - 212);
  sub_41640(&unk_72612, 64, "%d", *(_DWORD *)(v2 - 212));
  sub_3EA04("battery-voltage");
  if ( v112 != 0 )
    v113 = "yes";
  else
    v113 = "no";
  sub_41640(&unk_72652, 64, "%a", *(double *)&v113);
  v114 = sub_3E5E4("battery-soc-ok");
  v115 = sub_228D8(v114);
  sub_41640(&unk_72692, 64, "%d", v115);
  v116 = sub_3E5E4("charger-screen-enabled");
  v117 = sub_228D8(v116);
  sub_41640(&unk_726D2, 64, "%d", v117);
  v118 = sub_3E5E4("off-mode-charge");
  if ( (unsigned __int8)sub_228A8(v118) != 0 )
    v119 = "yes";
  else
    v119 = "no";
  v120 = sub_3DB08("unlocked", v119);
  v121 = sub_F550(v120);
  sub_3EA0C(v121);
  sub_3E5E4("hw-revision");
  sub_3EA04("parallel-download-flash");
  for ( i = 0; i != 400; i += 16 )
    sub_3AA44(*(_UNKNOWN **)((char *)&off_54078 + i + 16), *(_UNKNOWN **)((char *)&off_54078 + i + 24));
  *(_QWORD *)(v2 - 144) = 0;
  v123 = sub_3E9F8("f", v2 - 144);
  v124 = v123;
  if ( v123 == 0 )
  {
    v126 = *(_QWORD *)(v2 - 144);
    if ( v126 != 0 )
    {
      v127 = sub_1D14(*(unsigned int *)(*(_QWORD *)(v126 + 8) + 12LL));
      if ( v127 != 0 )
      {
        v128 = v127;
        v124 = (*(__int64 (__fastcall **)(__int64, _QWORD, _QWORD, _QWORD, __int64))(v126 + 24))(
                 v126,
                 **(unsigned int **)(v126 + 8),
                 *(_QWORD *)(*(_QWORD *)(v126 + 8) + 24LL),
                 *(unsigned int *)(*(_QWORD *)(v126 + 8) + 12LL),
                 v127);
        if ( v124 == 0 )
          dword_72420 = *(_BYTE *)(v128 + (unsigned int)(*(_DWORD *)(*(_QWORD *)(v126 + 8) + 12LL) - 1)) & 1;
        v123 = sub_1D3C(v128);
      }
      else
      {
        v123 = sub_286C4(0);
        if ( (_BYTE)v123 != 0 )
        {
          v123 = sub_3E56C(v123);
          if ( (_BYTE)v123 != 0 )
            v123 = sub_3E584(v123, "Failed to allocate memory for unlock value \n");
        }
        v124 = 0x8000000000000009uLL;
      }
    }
    else
    {
      v124 = 0x800000000000000EuLL;
    }
  }
  v125 = sub_286C4(v123);
  if ( (_BYTE)v125 != 0 )
  {
    v125 = sub_3E6E8();
    if ( (_BYTE)v125 != 0 )
      v125 = sub_3E8FC();
  }
  if ( v124 != 0 )
  {
    v14 = sub_286C4(v125);
    if ( (_BYTE)v14 != 0 )
    {
      v14 = sub_3E56C(v14);
      if ( (_BYTE)v14 != 0 )
        v14 = sub_2824C(0x80000000LL, "Error Reading FRP partition: %r\n", v124);
    }
  }
  else
  {
    sub_3EC08(v125);
    sub_3ED40(&unk_72752, 64);
    sub_3DB08("model-name", &unk_72752);
    v14 = sub_3DB08("support-erase-frp", "yes");
  }
LABEL_183:
  v8 = 0;
LABEL_184:
  if ( v4 == *v6 )
  {
    *v3 = v2;
    return v8;
  }
  else
  {
    v130 = sub_D774(v14);
    result = sub_286C4(v130);
    if ( (_BYTE)result != 0 )
    {
      result = sub_3E56C(result);
      if ( (_BYTE)result != 0 )
        result = sub_3E584(result, "Fatal error sending command response. Exiting.\r\n");
    }
    byte_6B406 = 1;
  }
  return result;
}
